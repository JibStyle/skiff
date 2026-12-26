;;; -*- lexical-binding: t; -*-

(require 'ert)
(require 'skiff)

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
