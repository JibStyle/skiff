;;; skiff.el --- Human-controlled Markdown chat -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'llm)
(require 'markdown-mode)

(defvar skiff-provider nil
  "LLM provider configured externally.")

(cl-defstruct skiff--run
  buffer source provider prompt tool status pending request)

(defvar-local skiff--run nil)
(defvar-local skiff--output nil)
(defvar-local skiff--draft nil)

(defvar-keymap skiff-mode-map
  :doc "Keymap for Skiff minor mode."
  "C-c ! s" #'skiff-send
  "C-c ! a" #'skiff-approve
  "C-c ! r" #'skiff-reject
  "C-c ! n" #'skiff-continue
  "C-c ! k" #'skiff-cancel)

(define-minor-mode skiff-mode
  "Compose below the Draft heading; send with \\[skiff-send].
Approve with \\[skiff-approve], reject with \\[skiff-reject],
continue with \\[skiff-continue], cancel with \\[skiff-cancel].

Displayed transcript edits do not change structured conversation history.
Transcript protection is not implemented."
  :lighter " Skiff"
  :keymap skiff-mode-map)

(defun skiff--active-p (run)
  "Whether RUN may accept asynchronous callbacks."
  (and (buffer-live-p (skiff--run-buffer run))
       (eq (buffer-local-value 'skiff--run (skiff--run-buffer run))
           run)
       (memq (skiff--run-status run) '(running waiting))))

(defun skiff--record (run heading text)
  "Append HEADING and TEXT to RUN's displayed transcript."
  (when (buffer-live-p (skiff--run-buffer run))
    (with-current-buffer (skiff--run-buffer run)
      (save-excursion
        (goto-char skiff--output)
        (insert (format "## %s\n\n%s\n\n" heading text))))))

(defun skiff--offer (run callback reason)
  "Queue CALLBACK for RUN without extracting source text.
REASON is untrusted explanatory text supplied by the model."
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
          (skiff--record
           run "Read approval required"
           (format
            (concat "Source: %S; accessible positions: %d-%d.\n\n"
                    "Model reason (untrusted): %s\n\n"
                    "C-c ! a approves; C-c ! r rejects. "
                    "Approval records text locally, not remotely.")
            (buffer-name source) (nth 1 entry) (nth 2 entry)
            reason))
          (message "Skiff: waiting for read approval"))))))

(defun skiff--resolve (approve)
  "Resolve one pending call; APPROVE permits source extraction."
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
    (skiff--record run "Read decision"
                   (if approve "Approved locally." "Rejected."))
    (funcall (car entry) result)))

(defun skiff-approve ()
  "Approve one pending source read in this conversation."
  (interactive)
  (skiff--resolve t))

(defun skiff-reject ()
  "Reject one pending source read without extracting its text."
  (interactive)
  (skiff--resolve nil))

(defun skiff--fail (run text)
  "Mark RUN failed and display TEXT."
  (when (skiff--active-p run)
    (setf (skiff--run-status run) 'failed
          (skiff--run-pending run) nil
          (skiff--run-request run) nil)
    (skiff--record run "Error" text)
    (message "Skiff failed; start a new conversation")))

(defun skiff--send-request (run)
  "Make one API request for RUN, without automatic continuation."
  (setf (skiff--run-status run) 'running
        (skiff--run-request run) nil)
  (message "Skiff: requesting")
  (condition-case err
      (let ((request
             (llm-chat-async
              (skiff--run-provider run)
              (skiff--run-prompt run)
              (lambda (result)
                (when (skiff--active-p run)
                  (setf (skiff--run-request run) nil
                        (skiff--run-status run)
                        (if (plist-get result :tool-uses)
                            'ready
                          'done))
                  (when-let* ((text (plist-get result :text)))
                    (skiff--record run "Assistant" text))
                  (when (plist-get result :tool-uses)
                    (skiff--record
                     run "Tool turn complete"
                     (concat
                      "Results recorded locally. C-c ! n sends them "
                      "to the provider; C-c ! k ends the conversation.")))
                  (message "Skiff: %s" (skiff--run-status run))))
              (lambda (type text)
                (skiff--fail run (format "%s: %s" type text)))
              t)))
        (when (skiff--active-p run)
          (setf (skiff--run-request run) request)))
    (error (skiff--fail run (error-message-string err)))))

(defun skiff-send ()
  "Send this conversation's draft to the provider in one request.
Displayed transcript edits do not alter structured history."
  (interactive)
  (unless (and skiff--run
               (memq (skiff--run-status skiff--run) '(idle done)))
    (user-error "Cannot send now; finish the tool turn or start anew"))
  (let* ((run skiff--run)
         (text (buffer-substring-no-properties
                skiff--draft (point-max))))
    (when (string-match-p "\\`[[:space:]]*\\'" text)
      (user-error "Draft is empty"))
    (if (skiff--run-prompt run)
        (llm-chat-prompt-append-response (skiff--run-prompt run) text)
      (setf (skiff--run-prompt run)
            (llm-make-chat-prompt
             text :tools (list (skiff--run-tool run)))))
    (delete-region skiff--draft (point-max))
    (skiff--record run "User" text)
    (skiff--send-request run)))

(defun skiff-continue ()
  "Send recorded tool results in one further API request."
  (interactive)
  (unless (and skiff--run
               (eq (skiff--run-status skiff--run) 'ready)
               (null (skiff--run-pending skiff--run)))
    (user-error "No completed tool turn to continue"))
  (skiff--send-request skiff--run))

(defun skiff-cancel ()
  "End this conversation, invalidating callbacks before cancellation."
  (interactive)
  (when (and skiff--run
             (not (eq (skiff--run-status skiff--run) 'cancelled)))
    (let* ((run skiff--run)
           (request (skiff--run-request run)))
      (setf (skiff--run-status run) 'cancelled
            (skiff--run-pending run) nil
            (skiff--run-request run) nil)
      (when request
        (condition-case err
            (llm-cancel-request request)
          (error
           (message "Transport cancellation: %s"
                    (error-message-string err)))))
      (message "Skiff ended; use M-x skiff for a new conversation"))))

(defun skiff (source)
  "Open a Markdown conversation using explicitly selected SOURCE.
Opening makes no API request.  `skiff-send' contacts the provider."
  (interactive
   (list
    (get-buffer
     (read-buffer "Skiff source buffer: " (current-buffer) t))))
  (unless skiff-provider
    (user-error "Configure skiff-provider before starting a chat"))
  (unless (buffer-live-p source)
    (user-error "Source must be a live buffer"))
  (let* ((buffer (generate-new-buffer "*skiff*"))
         (run (make-skiff--run
               :buffer buffer :source source
               :provider skiff-provider :status 'idle)))
    (setf (skiff--run-tool run)
          (llm-make-tool
           :name "read_selected_buffer"
           :description "Read the selected buffer after human approval."
           :args '((:name "reason" :type string
                    :description "Why this read is needed"))
           :async t
           :function (lambda (callback reason)
                       (skiff--offer run callback reason))))
    (with-current-buffer buffer
      (markdown-mode)
      (skiff-mode 1)
      (setq-local skiff--run run)
      (insert
       (format
        (concat "# Skiff\n\nSource: %S\n\n"
                "Send: C-c ! s; approve/reject: C-c ! a / C-c ! r;\n"
                "continue: C-c ! n; end: C-c ! k.\n\n"
                "Transcript edits do not update conversation history.\n\n")
        (buffer-name source)))
      ;; Keep this marker before the heading during initialization.
      (setq-local skiff--output (copy-marker (point)))
      (insert "## Draft\n\n")
      ;; Later transcript insertions advance the output marker.
      (set-marker-insertion-type skiff--output t)
      ;; Draft typing must not advance the draft's starting boundary.
      (setq-local skiff--draft (copy-marker (point)))
      (add-hook 'kill-buffer-hook #'skiff-cancel nil t)
      (set-buffer-modified-p nil))
    (pop-to-buffer buffer)))

(provide 'skiff)
;;; skiff.el ends here
