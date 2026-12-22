;;; skiff.el --- Approval proof -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'llm)

(cl-defstruct skiff--run
  buffer source provider prompt status pending request)

(defvar-local skiff--run nil)

(defun skiff--active-p (run)
  "Accept callbacks only for a live, active RUN."
  (and (buffer-live-p (skiff--run-buffer run))
       (memq (skiff--run-status run) '(running waiting))))

(defun skiff--offer (run callback)
  "Queue CALLBACK without reading source text."
  (when (skiff--active-p run)
    (let ((source (skiff--run-source run)))
      (if (not (buffer-live-p source))
          (funcall callback "Source buffer no longer exists.")
        (let ((entry
               (with-current-buffer source
                 (list callback (point-min) (point-max)
                       (buffer-chars-modified-tick)))))
          (setf (skiff--run-pending run)
                (append (skiff--run-pending run) (list entry))
                (skiff--run-status run) 'waiting)
          (message "Skiff: read %S, positions %d-%d? Approve or reject."
                   (buffer-name source) (nth 1 entry) (nth 2 entry)))))))

(defun skiff--resolve (approve)
  "Resolve one pending call; APPROVE permits reading."
  (let* ((run skiff--run)
         (entry (and run (car (skiff--run-pending run))))
         (result "Denied by user."))
    (unless (and entry (skiff--active-p run))
      (user-error "No active approval in this buffer"))
    (when approve
      (unless (buffer-live-p (skiff--run-source run))
        (user-error "Source disappeared; reject instead"))
      (setq result
            (with-current-buffer (skiff--run-source run)
              (unless (equal (cdr entry)
                             (list (point-min) (point-max)
                                   (buffer-chars-modified-tick)))
                (user-error "Source changed; reject instead"))
              (when (> (- (point-max) (point-min)) 16000)
                (user-error "Source exceeds 16000 characters; reject"))
              (buffer-substring-no-properties
               (point-min) (point-max)))))
    (setf (skiff--run-pending run)
          (cdr (skiff--run-pending run)))
    (funcall (car entry) result)))

(defun skiff-approve ()
  "Approve one pending read in this proof buffer."
  (interactive)
  (skiff--resolve t))

(defun skiff-reject ()
  "Reject one pending read without extracting text."
  (interactive)
  (skiff--resolve nil))

(defun skiff--send (run)
  "Make one API request for RUN."
  (setf (skiff--run-status run) 'running)
  (condition-case err
      (setf (skiff--run-request run)
            (llm-chat-async
             (skiff--run-provider run)
             (skiff--run-prompt run)
             (lambda (result)
               (when (skiff--active-p run)
                 (setf (skiff--run-status run)
                       (if (plist-get result :tool-uses) 'ready 'done))
                 (with-current-buffer (skiff--run-buffer run)
                   (goto-char (point-max))
                   (insert (format "\nResult: %S\n" result)))
                 (message "Skiff: %s" (skiff--run-status run))))
             (lambda (type text)
               (when (skiff--active-p run)
                 (setf (skiff--run-status run) 'failed)
                 (message "Skiff error: %s: %s" type text)))
             t))
    (error
     (setf (skiff--run-status run) 'failed)
     (message "Skiff error: %s" (error-message-string err)))))

(defun skiff-start (provider source text)
  "Start a proof using PROVIDER, SOURCE buffer, and prompt TEXT.
This contacts the provider.  SOURCE is the only readable buffer."
  (unless (buffer-live-p source)
    (user-error "Source must be a live buffer"))
  (let* ((buffer (generate-new-buffer "*skiff*"))
         (run (make-skiff--run
               :buffer buffer :source source :provider provider))
         (tool (llm-make-tool
                :name "read_selected_buffer"
                :description "Read the selected buffer after human approval."
                :args '((:name "reason" :type string
                         :description "Why this read is needed"))
                :async t
                :function (lambda (callback _reason)
                            (skiff--offer run callback)))))
    (setf (skiff--run-prompt run)
          (llm-make-chat-prompt text :tools (list tool)))
    (with-current-buffer buffer
      (setq skiff--run run)
      (add-hook 'kill-buffer-hook #'skiff-cancel nil t)
      (insert "Skiff approval proof\n"))
    (pop-to-buffer buffer)
    (skiff--send run)))

(defun skiff-continue ()
  "Send completed tool results in one further API request."
  (interactive)
  (unless (and skiff--run
               (eq (skiff--run-status skiff--run) 'ready))
    (user-error "No completed tool turn to continue"))
  (skiff--send skiff--run))

(defun skiff-cancel ()
  "Invalidate approvals first, then attempt transport cancellation."
  (interactive)
  (when skiff--run
    (setf (skiff--run-status skiff--run) 'cancelled
          (skiff--run-pending skiff--run) nil)
    (when (skiff--run-request skiff--run)
      (condition-case err
          (llm-cancel-request (skiff--run-request skiff--run))
        (error (message "Transport cancellation: %s"
                        (error-message-string err)))))
    (setf (skiff--run-request skiff--run) nil)))

(provide 'skiff)
;;; skiff.el ends here
