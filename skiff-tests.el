;;; skiff-tests.el --- Offline Skiff tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'skiff)

(ert-deftest skiff-test-rejection-does-not-read-or-request ()
  "Rejecting resolves the tool without reading or contacting a provider."
  (with-temp-buffer
    (insert "Synthetic source; not for transmission.")
    (let ((source (current-buffer))
          (substring-function
           (symbol-function 'buffer-substring-no-properties))
          (reads 0)
          (requests 0)
          results)
      (with-temp-buffer
        (let ((run (make-skiff--run
                    :buffer (current-buffer)
                    :source source
                    :status 'running)))
          (setq-local skiff--run run)
          (setq-local skiff--output (copy-marker (point) t))
          (cl-letf
              (((symbol-function 'buffer-substring-no-properties)
                (lambda (start end)
                  (when (eq (current-buffer) source)
                    (cl-incf reads))
                  (funcall substring-function start end)))
               ((symbol-function 'llm-chat-async)
                (lambda (&rest _args)
                  (cl-incf requests)
                  (error "Unexpected provider request in offline test"))))
            (skiff--offer
             run (lambda (result) (push result results))
             "Synthetic test reason")
            (should (eq (skiff--run-status run) 'waiting))
            (should (= (length (skiff--run-pending run)) 1))
            (should (= reads 0))
            (should-not results)
            (skiff-reject)
            (should (equal results '("Denied by user.")))
            (should-not (skiff--run-pending run))
            (should (= reads 0))
            (should (= requests 0))))))))

(ert-deftest skiff-test-stale-source-blocks-approval ()
  "A changed source blocks approval without reading or requesting."
  (with-temp-buffer
    (insert "Synthetic source.")
    (let ((source (current-buffer))
          (substring-function
           (symbol-function 'buffer-substring-no-properties))
          (reads 0)
          (requests 0)
          results)
      (with-temp-buffer
        (let ((run (make-skiff--run
                    :buffer (current-buffer)
                    :source source
                    :status 'running)))
          (setq-local skiff--run run)
          (setq-local skiff--output (copy-marker (point) t))
          (cl-letf
              (((symbol-function 'buffer-substring-no-properties)
                (lambda (start end)
                  (when (eq (current-buffer) source)
                    (cl-incf reads))
                  (funcall substring-function start end)))
               ((symbol-function 'llm-chat-async)
                (lambda (&rest _args)
                  (cl-incf requests)
                  (error "Unexpected provider request in offline test"))))
            (skiff--offer
             run (lambda (result) (push result results))
             "Synthetic test reason")
            ;; Change content while preserving accessible bounds.
            (with-current-buffer source
              (goto-char (point-min))
              (delete-char 1)
              (insert "s"))
            (should-error (skiff-approve) :type 'user-error)
            (should (eq (skiff--run-status run) 'waiting))
            (should (= (length (skiff--run-pending run)) 1))
            (should-not results)
            (should (= reads 0))
            (should (= requests 0))
            ;; A blocked approval must still permit rejection.
            (skiff-reject)
            (should (equal results '("Denied by user.")))
            (should-not (skiff--run-pending run))
            (should (= reads 0))
            (should (= requests 0))))))))

(provide 'skiff-tests)
;;; skiff-tests.el ends here
