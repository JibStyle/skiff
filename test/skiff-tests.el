;;; -*- lexical-binding: t; -*-

(require 'ert)
(require 'skiff)
(require 'cl-lib)

(ert-deftest skiff-usage-adapter-plain-response ()
  (with-temp-buffer
    (let ((skiff--request-token (make-symbol "request"))
          received)
      (funcall
       (skiff--llm-response-callback
        (lambda (text) (setq received text)))
       "Answer")
      (should (equal received "Answer")))))

(ert-deftest skiff-usage-adapter-multi-output ()
  (with-temp-buffer
    (let ((skiff--request-token (make-symbol "request"))
          received counts events)
      (funcall
       (skiff--llm-response-callback
        (lambda (text)
          (setq received text)
          (push 'text events))
        (lambda (input output)
          (setq counts (list input output))
          (push 'usage events)))
       '(:text "Answer" :input-tokens 120 :output-tokens 0))
      (should (equal received "Answer"))
      (should (equal counts '(120 0)))
      (should (equal (nreverse events) '(usage text))))))

(ert-deftest skiff-usage-adapter-missing-fields ()
  (with-temp-buffer
    (let ((skiff--request-token (make-symbol "request"))
          received counts)
      (funcall
       (skiff--llm-response-callback
        (lambda (text) (setq received text))
        (lambda (input output) (setq counts (list input output))))
       '(:input-tokens 120))
      (should (equal received ""))
      (should (equal counts '(120 nil))))))

(ert-deftest skiff-usage-adapter-stale-response ()
  (with-temp-buffer
    (let* ((skiff--request-token (make-symbol "old"))
           called
           (callback
            (skiff--llm-response-callback
             (lambda (_) (setq called t))
             (lambda (_input _output) (setq called t)))))
      (setq skiff--request-token (make-symbol "new"))
      (funcall callback '(:text "Stale" :input-tokens 120))
      (should-not called))))

(ert-deftest skiff-usage-adapter-streaming-wiring ()
  (dolist (enabled '(nil t))
    (with-temp-buffer
      (let ((skiff--request-token (make-symbol "request"))
            partial final requested-multi counts completed handle)
        (cl-letf
            (((symbol-function 'skiff--llm-provider)
              (lambda () 'test-provider))
             ((symbol-function 'skiff--llm-context)
              (lambda () nil))
             ((symbol-function 'llm-chat-streaming)
              (lambda (provider _prompt partial-cb final-cb _error-cb
                                &optional multi-output)
                (should (eq provider 'test-provider))
                (setq partial partial-cb
                      final final-cb
                      requested-multi multi-output)
                'test-handle)))
          (setq handle
                (skiff--llm-send
                 '("Question") (current-buffer) (point-min)
                 (lambda () (setq completed t))
                 (when enabled
                   (lambda (input output)
                     (push (list input output) counts))))))
        (should (eq handle 'test-handle))
        (should (eq requested-multi enabled))
        (funcall partial
                 (if enabled
                     '(:text "Hel" :input-tokens 10)
                   "Hel"))
        (should (equal (buffer-string) "Hel"))
        (should-not completed)
        (when enabled
          (should (equal counts '((10 nil)))))
        (funcall final
                 (if enabled
                     '(:text "Hello" :input-tokens 10 :output-tokens 2)
                   "Hello"))
        (should (equal (buffer-string) "Hello"))
        (should completed)
        (should (equal counts
                       (when enabled '((10 2) (10 nil)))))))))

(ert-deftest skiff-usage-adapter-title-wiring ()
  (dolist (enabled '(nil t))
    (with-temp-buffer
      (let ((skiff--request-token (make-symbol "request"))
            (reply
             (concat "{\"conversation-title\":\"Conversation\","
                     "\"user-title\":\"Question\","
                     "\"assistant-title\":\"Answer\"}"))
            final requested-multi received counts events handle)
        (cl-letf
            (((symbol-function 'skiff--llm-provider)
              (lambda () 'test-provider))
             ((symbol-function 'llm-chat-async)
              (lambda (provider _prompt final-cb _error-cb
                                &optional multi-output)
                (should (eq provider 'test-provider))
                (setq final final-cb
                      requested-multi multi-output)
                'test-handle)))
          (setq handle
                (skiff--llm-send-title-request
                 '("Question" "Answer")
                 (lambda (text)
                   (setq received text)
                   (push 'text events))
                 (when enabled
                   (lambda (input output)
                     (setq counts (list input output))
                     (push 'usage events))))))
        (should (eq handle 'test-handle))
        (should (eq requested-multi enabled))
        (funcall final
                 (if enabled
                     (list :text reply :input-tokens 20 :output-tokens 8)
                   reply))
        (should (equal received reply))
        (should (equal counts (when enabled '(20 8))))
        (should (equal (nreverse events)
                       (if enabled '(usage text) '(text))))))))
