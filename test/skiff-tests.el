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

(ert-deftest skiff-usage-disabled ()
  (with-temp-buffer
    (let ((skiff-log-usage nil))
      (skiff--usage-begin)
      (skiff--usage-start 'answer)
      (skiff--usage-update 10 2)
      (skiff--usage-finish 'completed)
      (should-not skiff--usage)
      (should-not (skiff--usage-summary)))))

(ert-deftest skiff-usage-counts-and-sequence ()
  (with-temp-buffer
    (let ((skiff-log-usage t)
          (inhibit-message t)
          (message-log-max nil))
      (skiff--usage-begin)
      ;; Changing the option does not affect this sequence.
      (setq skiff-log-usage nil)
      (skiff--usage-start 'answer)
      (skiff--usage-update 10 0)
      (should
       (equal (plist-get (plist-get skiff--usage :current)
                         :output-tokens)
              0))
      (skiff--usage-update nil 3)
      (skiff--usage-update -1 1.5)
      (skiff--usage-finish 'completed)
      (let ((record (car (plist-get skiff--usage :records))))
        (should (equal (plist-get record :input-tokens) 10))
        (should (equal (plist-get record :output-tokens) 3))
        (should (= (skiff--usage-total record) 13))
        (should (>= (plist-get record :elapsed-seconds) 0)))
      (skiff--usage-start 'titles)
      (skiff--usage-update 4 nil)
      (skiff--usage-finish 'completed)
      (should (= (length (plist-get skiff--usage :records)) 2))
      (should
       (string-match-p
        (regexp-quote "known total: 13 tokens")
        (skiff--usage-summary)))
      (skiff--request-progress "done." t)
      (should-not skiff--usage))))

(ert-deftest skiff-usage-failure-and-cancellation ()
  (dolist (outcome '(failed cancelled))
    (with-temp-buffer
      (let ((skiff-log-usage t)
            (skiff--request-token (make-symbol "request"))
            report)
        (skiff--usage-begin)
        (skiff--usage-start 'answer)
        (skiff--usage-update 10 nil)
        (cl-letf (((symbol-function 'message)
                   (lambda (format-string &rest args)
                     (setq report (apply #'format format-string args)))))
          (if (eq outcome 'failed)
              (skiff--request-fail 'test-error "Test failure")
            ;; No handle: cancellation must still settle and clear.
            (skiff--do-cancel)))
        (should
         (string-match-p
          (regexp-quote
           (format "answer %s: 10 in / ? out / ? total tokens"
                   outcome))
          report))
        (should-not skiff--request-token)
        (should-not skiff--request)
        (should-not skiff--usage)))))

(ert-deftest skiff-usage-send-lifecycle ()
  (dolist (scenario '(answer titles title-error disabled))
    (with-temp-buffer
      (markdown-mode)
      (insert "# Conversation\n\n## User\n\nhi\n")
      (syntax-propertize (point-max))
      (should (equal (skiff--conversation-get-messages) '("hi")))
      (let ((skiff-log-usage (not (eq scenario 'disabled)))
            (skiff-generate-titles
             (memq scenario '(titles title-error)))
            (skiff-normalize-responses nil)
            (inhibit-message t)
            (message-log-max nil)
            answer-success title-success title-error)
        (cl-letf
            (((symbol-function 'skiff--llm-provider)
              (lambda () 'test-provider))
             ((symbol-function 'skiff--llm-context)
              (lambda () nil))
             ((symbol-function 'llm-chat-streaming)
              (lambda (_provider _prompt _partial success _error
                                 &optional multi-output)
                (should (eq multi-output skiff-log-usage))
                (setq answer-success success)
                'answer-handle))
             ((symbol-function 'llm-chat-async)
              (lambda (_provider _prompt success error-callback
                                 &optional multi-output)
                (should multi-output)
                (setq title-success success
                      title-error error-callback)
                'title-handle)))
          (skiff--do-send)
          (should skiff--request-token)
          (should (eq skiff--request 'answer-handle))
          (should (eq (not (null skiff--usage)) skiff-log-usage))
          (funcall answer-success
                   (if skiff-log-usage
                       '(:text "Hello" :input-tokens 10 :output-tokens 2)
                     "Hello"))
          (syntax-propertize (point-max))
          (should (equal (skiff--conversation-get-messages)
                         '("hi" "Hello" "")))
          (if skiff-generate-titles
              (progn
                (should skiff--request-token)
                (should (eq skiff--request 'title-handle))
                (let ((records (plist-get skiff--usage :records))
                      (current (plist-get skiff--usage :current)))
                  (should (= (length records) 1))
                  (should (eq (plist-get (car records) :kind) 'answer))
                  (should (eq (plist-get current :kind) 'titles)))
                (if (eq scenario 'title-error)
                    (funcall title-error 'test-error "Title failure")
                  (funcall
                   title-success
                   (list
                    :text
                    (concat "{\"conversation-title\":\"Greeting\","
                            "\"user-title\":\"Hello\","
                            "\"assistant-title\":\"Reply\"}")
                    :input-tokens 20 :output-tokens 8))
                  (goto-char (point-min))
                  (should (equal (thing-at-point 'line t)
                                 "# Greeting\n"))))
            (should-not title-success))
          (should-not skiff--request-token)
          (should-not skiff--request)
          (should-not skiff--usage))))))

(ert-deftest skiff-usage-cancel-and-resend ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n## User\n\nhi\n")
    (syntax-propertize (point-max))
    (should (equal (skiff--conversation-get-messages) '("hi")))
    (let ((skiff-log-usage t)
          (skiff-generate-titles nil)
          (skiff-normalize-responses nil)
          (inhibit-message t)
          (message-log-max nil)
          partial success old-partial old-success cancelled)
      (cl-letf
          (((symbol-function 'skiff--llm-provider)
            (lambda () 'test-provider))
           ((symbol-function 'skiff--llm-context)
            (lambda () nil))
           ((symbol-function 'llm-chat-streaming)
            (lambda (_provider _prompt partial-cb success-cb _error
                               &optional multi-output)
              (should multi-output)
              (setq partial partial-cb
                    success success-cb)
              'test-handle))
           ((symbol-function 'llm-cancel-request)
            (lambda (handle) (setq cancelled handle))))
        (skiff--do-send)
        (setq old-partial partial
              old-success success)
        (funcall partial '(:text "Partial" :input-tokens 10))
        (skiff--do-cancel)
        (should (eq cancelled 'test-handle))
        (should-not skiff--request-token)
        (should-not skiff--request)
        (should-not skiff--usage)
        ;; Simulate manual transcript repair after cancellation.
        (erase-buffer)
        (insert "# Conversation\n\n## User\n\nTry again\n")
        (syntax-propertize (point-max))
        (should (equal (skiff--conversation-get-messages) '("Try again")))
        (skiff--do-send)
        (let ((token skiff--request-token)
              (text (buffer-string)))
          (funcall old-partial
                   '(:text "Stale" :input-tokens 999))
          (funcall old-success
                   '(:text "Stale final" :output-tokens 999))
          (should (eq token skiff--request-token))
          (should (equal text (buffer-string)))
          (should-not
           (plist-get (plist-get skiff--usage :current)
                      :input-tokens)))
        (funcall success
                 '(:text "Fresh" :input-tokens 4 :output-tokens 1))
        (syntax-propertize (point-max))
        (should (equal (skiff--conversation-get-messages)
                       '("Try again" "Fresh" "")))
        (should-not skiff--request-token)
        (should-not skiff--request)
        (should-not skiff--usage)))))

(ert-deftest skiff-usage-column-selection ()
  (let ((record '(:kind answer :input-tokens 1200 :output-tokens 0)))
    (should (equal (skiff--usage-cell record 'input-tokens) "1200"))
    (should (equal (skiff--usage-cell record 'total-tokens) "1200"))
    (should (equal (skiff--usage-cell record 'model) ""))
    (should (equal (skiff--usage-render (list record) nil) ""))
    (should-error (skiff--usage-render nil '(unknown)))
    (should-error (skiff--usage-render nil '(kind kind)))))

(ert-deftest skiff-usage-table-rendering ()
  (let* ((records
          '((:kind answer :input-tokens 1200 :output-tokens 0)))
         (rendered
          (skiff--usage-render records '(kind total-tokens))))
    (with-temp-buffer
      (markdown-mode)
      (insert rendered)
      (syntax-propertize (point-max))
      (goto-char (point-min))
      (should (equal (thing-at-point 'line t) "**API usage**\n"))
      (forward-line 2)
      (should (markdown-table-at-point-p))
      (should (equal (markdown-table-get-cell 1) "Kind"))
      (forward-line 2)
      (should (equal (markdown-table-get-cell 1) "answer"))
      (should (equal (markdown-table-get-cell 2) "1200"))
      (forward-line 1)
      (should (equal (markdown-table-get-cell 1) "Known total"))
      (should (equal (markdown-table-get-cell 2) "1200"))
      (forward-line 1)
      (should (eobp)))))

(ert-deftest skiff-usage-column-snapshot ()
  (with-temp-buffer
    (let ((skiff-log-usage t)
          (skiff-usage-columns (list 'kind 'total-tokens)))
      (skiff--usage-begin)
      (setcar skiff-usage-columns 'model)
      (should
       (equal (plist-get skiff--usage :columns)
              '(kind total-tokens))))))

(ert-deftest skiff-usage-table-cell-escaping ()
  (should
   (equal (skiff--usage-cell-text "a|b\n*c*")
          "a&#124;b &#42;c&#42;")))
(ert-deftest skiff-usage-read-rendered-table ()
  (let* ((records
          '((:kind answer :input-tokens 1200 :output-tokens 0)
            (:kind titles :input-tokens 20)))
         (rendered
          (skiff--usage-render
           records '(kind input-tokens output-tokens))))
    (with-temp-buffer
      (markdown-mode)
      (insert rendered)
      (syntax-propertize (point-max))
      (goto-char (point-min))
      (forward-line 2)
      (let ((before (buffer-string))
            (position (point))
            (table (skiff--usage-read-table)))
        (should
         (equal
          table
          '(
            :columns (kind input-tokens output-tokens)
            :rows (("answer" "1200" "0")
                   ("titles" "20" "")))))
        (should (= (point) position))
        (should (equal (buffer-string) before))
        (should
         (equal
          (skiff--usage-project-rows table '(output-tokens model kind))
          '(("0" "" "answer")
            ("" "" "titles"))))
        (should-not (skiff--usage-project-rows table nil))))))

(ert-deftest skiff-usage-read-numeric-only-table ()
  (with-temp-buffer
    (markdown-mode)
    (insert "| Input |\n| --- |\n| 10 |\n| 0 |\n| 999 |\n")
    (syntax-propertize (point-max))
    (goto-char (point-min))
    ;; The last row is discarded even when its total is incorrect.
    (should
     (equal (skiff--usage-read-table)
            '(:columns (input-tokens) :rows (("10") ("0")))))))

(ert-deftest skiff-usage-read-rejects-malformed-tables ()
  (dolist
      (text
       '("| Unknown |\n| --- |\n| total |\n"
         "| Kind | Kind |\n| --- | --- |\n| total | |\n"
         "| Input |\n| --- |\n| -1 |\n| 0 |\n"
         "| Input |\n| --- |\n| 1,000 |\n| 0 |\n"
         "| Input |\n| --- |\n| 1 | 2 |\n| 0 |\n"
         "| Input |\n| --- |\n"))
    (with-temp-buffer
      (markdown-mode)
      (insert text)
      (syntax-propertize (point-max))
      (goto-char (point-min))
      (should-error (skiff--usage-read-table)))))

(ert-deftest skiff-usage-project-preserves-rendered-cells ()
  (let ((table
         '(
           :columns (model input-tokens)
           :rows (("a&#124;b" "12")))))
    (should
     (equal
      (skiff--usage-project-rows table '(input-tokens model outcome))
      '(("12" "a&#124;b" ""))))))

(ert-deftest skiff-usage-number-validation ()
  (should (= (skiff--usage-number "0" 'integer) 0))
  (should (= (skiff--usage-number "1.5" 'decimal) 1.5))
  (should-not (skiff--usage-number "" 'integer))
  (should-error (skiff--usage-number "1.5" 'integer))
  (should-error (skiff--usage-number "NaN" 'decimal)))

(ert-deftest skiff-usage-merge-column-migration ()
  (let* ((table
          '(:columns (kind input-tokens)
                     :rows (("answer" "10"))))
         (before (copy-tree table))
         (rendered
          (skiff--usage-merge-table
           table
           '((:kind titles :input-tokens 4 :output-tokens 2))
           '(output-tokens kind input-tokens))))
    (should (equal table before))
    (with-temp-buffer
      (markdown-mode)
      (insert rendered)
      (syntax-propertize (point-max))
      (goto-char (point-min))
      (forward-line 2)
      (should
       (equal
        (skiff--usage-read-table)
        '(:columns (output-tokens kind input-tokens)
                   :rows (("" "answer" "10")
                          ("2" "titles" "4"))))))))

(ert-deftest skiff-usage-merge-does-not-reconstruct-old-totals ()
  (let ((table
         '(:columns (input-tokens output-tokens)
                    :rows (("10" "2")))))
    (with-temp-buffer
      (markdown-mode)
      (insert
       (skiff--usage-merge-table
        table '((:input-tokens 4 :output-tokens 1))
        '(total-tokens)))
      (syntax-propertize (point-max))
      (goto-char (point-min))
      (forward-line 2)
      (should
       (equal (skiff--usage-read-table)
              '(:columns (total-tokens) :rows (("") ("5")))))
      (goto-char (markdown-table-end))
      (forward-line -1)
      (should (equal (markdown-table-get-cell 1) "5")))))

(ert-deftest skiff-usage-row-totals-known-values ()
  (should
   (equal
    (skiff--usage-row-totals
     '(("10" "" "1.2") ("0" "2" "0.8"))
     '(input-tokens output-tokens elapsed-seconds))
    '("10" "2" "2.0")))
  (should
   (equal
    (skiff--usage-row-totals '(("" "")) '(kind output-tokens))
    '("Known total" ""))))

(ert-deftest skiff-usage-merge-empty-columns-and-escaping ()
  (let ((table
         '(:columns (model)
                    :rows (("a&#124;b")))))
    (should (equal (skiff--usage-merge-table table nil nil) ""))
    (let ((rendered
           (skiff--usage-merge-table
            table '((:model "c|d")) '(model))))
      (should (string-search "a&#124;b" rendered))
      (should (string-search "c&#124;d" rendered))
      (should-not (string-search "&amp;#124;" rendered)))))

(defun skiff-test--usage-table ()
  "Read this conversation's usage table using fresh target markers."
  (let ((target (skiff--usage-target)))
    (unwind-protect
        (plist-get
         (skiff--usage-log (skiff--usage-preamble target))
         :table)
      (dolist (marker target)
        (set-marker marker nil)))))

(ert-deftest skiff-usage-persist-round-trip ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\nNotes stay here.\n\n## User\n\nhi\n")
    (goto-char (point-min))
    (let ((target (skiff--usage-target)))
      (skiff--usage-write
       target '((:kind answer :input-tokens 10))
       '(kind input-tokens))
      ;; Reusing target checks that insertion preserved its markers.
      (skiff--usage-write
       target '((:kind titles :input-tokens 4 :output-tokens 2))
       '(output-tokens kind input-tokens))
      (should
       (equal
        (skiff-test--usage-table)
        '(
          :columns (output-tokens kind input-tokens)
          :rows (("" "answer" "10") ("2" "titles" "4")))))
      (should (string-search "Notes stay here.\n\n" (buffer-string)))
      (syntax-propertize (point-max))
      (should (equal (skiff--conversation-get-messages) '("hi")))
      (let ((saved-text (buffer-string)))
        (with-temp-buffer
          (markdown-mode)
          (insert saved-text)
          (goto-char (point-min))
          (should (= (length
                      (plist-get (skiff-test--usage-table) :rows))
                     2))))
      (skiff--usage-write target nil nil)
      (should-not (string-search "**API usage**" (buffer-string)))
      (should
       (string-search
        "Notes stay here.\n\n" (buffer-string))))))

(ert-deftest skiff-usage-persist-malformed-log-unchanged ()
  (dolist
      (metadata
       '("**API usage**\n\nNot a table.\n\n"
         "**API usage**\n\n| Unknown |\n| --- |\n| total |\n\n"
         "**API usage**\n\n| Input |\n| --- |\n| 0 |\n\n\
**API usage**\n\n| Input |\n| --- |\n| 0 |\n\n"))
    (with-temp-buffer
      (markdown-mode)
      (insert "# Conversation\n\n" metadata "## User\n\nhi\n")
      (goto-char (point-min))
      (let ((target (skiff--usage-target))
            (before (buffer-string)))
        ;; Empty columns must not bypass malformed-log protection.
        (dolist (columns '((input-tokens) nil))
          (should-error
           (skiff--usage-write
            target '((:input-tokens 1)) columns))
          (should (equal before (buffer-string))))))))

(ert-deftest skiff-usage-persist-ignores-code-label ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n```text\n**API usage**\n```\n\n\
## User\n\nhi\n")
    (goto-char (point-min))
    (let ((target (skiff--usage-target)))
      (skiff--usage-write target '((:input-tokens 10)) '(input-tokens))
      (should
       (string-search
        "```text\n**API usage**\n```\n" (buffer-string)))
      (should
       (equal (plist-get (skiff-test--usage-table) :rows)
              '(("10")))))))

(ert-deftest skiff-usage-persist-rejects-changed-boundary ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n## User\n\nhi\n")
    (goto-char (point-min))
    (let ((target (skiff--usage-target)))
      (goto-char (cadr target))
      (insert "## Inserted message\n\n")
      (let ((before (buffer-string)))
        (should-error
         (skiff--usage-write
          target '((:input-tokens 10)) '(input-tokens)))
        (should (equal before (buffer-string)))))))

(ert-deftest skiff-usage-persist-failure-cleans-up ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n**API usage**\n\nBroken log.\n\n\
## User\n\nhi\n")
    (goto-char (point-min))
    (let ((skiff-log-usage t)
          report)
      (skiff--usage-begin)
      (skiff--usage-start 'answer)
      (skiff--usage-update 10 2)
      (skiff--usage-finish 'completed)
      (let ((before (buffer-string))
            (target (plist-get skiff--usage :target)))
        (cl-letf (((symbol-function 'message)
                   (lambda (format-string &rest args)
                     (setq report (apply #'format format-string args)))))
          (skiff--request-progress "done." t))
        (should (string-search "usage log unchanged:" report))
        (should (string-search "12 total tokens" report))
        (should (equal before (buffer-string)))
        (should-not skiff--usage)
        (dolist (marker target)
          (should-not (marker-buffer marker)))))))

(ert-deftest skiff-usage-persist-full-send ()
  (dolist (scenario '(answer titles failed cancelled disabled))
    (with-temp-buffer
      (markdown-mode)
      (insert "# First\n\n## User\n\nhi\n\n\
# Second\n\nDo not change this.\n\n## User\n\nother\n")
      (goto-char (point-min))
      (let ((skiff-log-usage (not (eq scenario 'disabled)))
            (skiff-usage-columns '(kind outcome model input-tokens))
            (skiff-generate-titles (eq scenario 'titles))
            (skiff-normalize-responses nil)
            (inhibit-message t)
            (message-log-max nil)
            success failure title-success
            prompts)
        (cl-letf
            (((symbol-function 'skiff--llm-provider)
              (lambda () 'test-provider))
             ((symbol-function 'llm-name)
              (lambda (_) "Test model"))
             ((symbol-function 'skiff--llm-context)
              (lambda () nil))
             ((symbol-function 'llm-chat-streaming)
              (lambda (_provider prompt _partial response error-callback
                                 &optional _multi)
                (push prompt prompts)
                (setq success response failure error-callback)
                'answer-handle))
             ((symbol-function 'llm-chat-async)
              (lambda (_provider prompt response _error &optional _multi)
                (push prompt prompts)
                (setq title-success response)
                'title-handle))
             ((symbol-function 'llm-cancel-request)
              (lambda (_) nil)))
          (syntax-propertize (point-max))
          (skiff--do-send)
          (pcase scenario
            ('failed (funcall failure 'test-error "Failure"))
            ('cancelled (skiff--do-cancel))
            (_
             (funcall success
                      (if skiff-log-usage
                          '(
                            :text "Hello" :input-tokens 10
                            :output-tokens 2)
                        "Hello"))))
          (when title-success
            (funcall
             title-success
             (list :text
                   (concat "{\"conversation-title\":\"Greeting\","
                           "\"user-title\":\"Question\","
                           "\"assistant-title\":\"Reply\"}")
                   :input-tokens 20 :output-tokens 3)))
          (should-not skiff--request-token)
          (should-not skiff--request)
          (should-not skiff--usage)
          (should
           (string-search
            "# Second\n\nDo not change this.\n\n## User\n\nother\n"
            (buffer-string)))
          (goto-char (point-min))
          (if (eq scenario 'disabled)
              (should-not (skiff-test--usage-table))
            (let ((rows
                   (plist-get (skiff-test--usage-table) :rows)))
              (should (= (length rows)
                         (if (eq scenario 'titles) 2 1)))
              (should (equal (nth 2 (car rows)) "Test model"))
              (should
               (equal (nth 1 (car rows))
                      (pcase scenario
                        ('failed "failed")
                        ('cancelled "cancelled")
                        (_ "completed"))))))
          (unless (eq scenario 'disabled)
            (goto-char (point-min))
            (search-forward "<!-- skiff:message-metadata -->")
            (let* ((beg (point))
                   (end (search-forward
                         "<!-- /skiff:message-metadata -->"))
                   (metadata
                    (buffer-substring-no-properties beg end)))
              (should (string-match-p "\\_<answer\\_>" metadata))
              (should
               (eq (not (null (string-search "Known total" metadata)))
                   (eq scenario 'titles)))
              (when (eq scenario 'titles)
                (should (string-match-p "\\_<titles\\_>" metadata)))))
          ;; No usage metadata entered either prompt.
          (dolist (prompt prompts)
            (should-not
             (string-search "**API usage**" (prin1-to-string prompt))))
          ;; Rebuilding history also excludes the persisted log.
          (when (memq scenario '(answer titles disabled))
            (syntax-propertize (point-max))
            (should
             (equal (skiff--conversation-get-messages)
                    '("hi" "Hello" "")))))))))

(ert-deftest skiff-usage-existing-log-excluded-from-prompt ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n")
    (insert
     (skiff--usage-render
      '((:kind answer :input-tokens 999)) '(kind input-tokens)))
    (insert "\n## User\n\nhi\n")
    (goto-char (point-min))
    (syntax-propertize (point-max))
    (should (equal (skiff--conversation-get-messages) '("hi")))))

(ert-deftest skiff-usage-persist-read-only-buffer ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n## User\n\nhi\n")
    (goto-char (point-min))
    (let ((target (skiff--usage-target))
          (before (buffer-string))
          (buffer-read-only t))
      (should-error
       (skiff--usage-write
        target '((:input-tokens 10)) '(input-tokens)))
      (should (equal before (buffer-string))))))

(ert-deftest skiff-markdown-render-guard ()
  (dolist (policy '(render strip-on-copy none))
    (dolist (enabled '(nil t))
      (with-temp-buffer
        (markdown-mode)
        (setq-local skiff-mode enabled)
        (let ((skiff-nested-markdown-policy policy)
              (markdown-code-lang-modes '(("derived" . gfm-mode)))
              calls)
          (should-error
           (skiff--guard-markdown-native-render
            (lambda (&rest _)
              (with-temp-buffer
                (dolist (lang '("derived" "emacs-lisp"))
                  (skiff--guard-markdown-native-render
                   (lambda (language &rest _) (push language calls))
                   lang 1 1)))
              (error "Deliberate failure"))
            "markdown" 1 1))
          (should-not skiff--markdown-render-context)
          (should
           (equal (reverse calls)
                  (if (and enabled (eq policy 'render))
                      '("emacs-lisp")
                    '("derived" "emacs-lisp")))))))))

(ert-deftest skiff-markdown-nested-language-contrast ()
  (dolist (language '("markdown" "emacs-lisp" ""))
    (with-temp-buffer
      (markdown-mode)
      (skiff-mode 1)
      (let ((skiff-nested-markdown-policy 'render)
            (markdown-fontify-code-blocks-natively t)
            (markdown-fontify-code-block-default-mode nil)
            (text (concat "````markdown\n\n```" language
                          "\n(message \"ok\")\n```\n\n````\n")))
        (insert text)
        (skiff-refresh-markdown)
        (should (equal text (buffer-substring-no-properties
                             (point-min) (point-max))))
        (goto-char (point-min))
        (search-forward "\"ok")
        (let ((faces (flatten-tree
                      (list (get-text-property (- (point) 2) 'face)))))
          (should (memq 'markdown-code-face faces))
          (when (equal language "emacs-lisp")
            (should (memq 'font-lock-string-face faces))))))))

(ert-deftest skiff-markdown-strip-on-copy ()
  (let* ((opaque
          (concat "~~~~elisp\n```markdown\nopaque\n```\n~~~~\n\n"
                  "````\n```markdown\nalso opaque\n```\n````\n\n"))
         (content
          (concat "```markdown\n# Heading\n```\n\n"
                  "~~~derived\nbody\n~~~\n\n" opaque))
         (stripped
          (concat "```\n# Heading\n```\n\n"
                  "~~~\nbody\n~~~\n\n" opaque))
         (markdown-code-lang-modes
          (cons '("derived" . gfm-mode) markdown-code-lang-modes))
         (kill-ring nil)
         (kill-ring-yank-pointer nil))
    (dolist (policy '(render strip-on-copy none))
      (dolist (language '("markdown" "derived" "elisp" nil))
        (dolist (omit '(nil t))
          (with-temp-buffer
            (markdown-mode)
            (insert content)
            (set-buffer-modified-p nil)
            (let ((skiff-nested-markdown-policy policy)
                  (inhibit-message t)
                  (message-log-max nil))
              (cl-letf (((symbol-function 'skiff--markdown-gfm-language)
                         (lambda (&optional _) language)))
                (let ((expected
                       (skiff--markdown-code-block
                        (if (and (eq policy 'strip-on-copy)
                                 (member language '("markdown" "derived"))
                                 (not omit))
                            stripped
                          content)
                        omit)))
                  (skiff-copy-code-as-kill (point-min) (point-max) omit)
                  (should (equal (car kill-ring) expected)))
                (should (string-search
                         "```markdown\n"
                         (skiff--markdown-code-block content)))))
            (should (equal content (buffer-substring-no-properties
                                    (point-min) (point-max))))
            (should-not (buffer-modified-p))))))))

(ert-deftest skiff-conversation-titles-command ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n## User\n\nhelo\n\n"
            "## Assistant\n\nHello\n\n## User\n\n")
    (goto-char (point-min))
    (let ((skiff-log-usage nil)
          (inhibit-message t)
          (message-log-max nil)
          callback)
      (cl-letf
          (((symbol-function
             'skiff--llm-send-conversation-title-request)
            (lambda (messages success &optional _usage)
              (should (equal messages '("helo" "Hello" "")))
              (setq callback success)
              'title-handle)))
        (skiff-generate-conversation-titles)
        (should (eq skiff--request 'title-handle))
        ;; Content-only edits while waiting must survive application.
        (search-forward "helo")
        (insert "!")
        (funcall
         callback
         (concat "{\"conversation-title\":\"Greeting\","
                 "\"message-titles\":[\"Question\",\"Reply\",\"Unused\"]}"))
        (should-not skiff--request-token)
        (should-not skiff--request)
        (should
         (equal (buffer-string)
                (concat "# Greeting\n\n## Question\n\nhelo!\n\n"
                        "## Reply\n\nHello\n\n## User\n\n")))))))

(ert-deftest skiff-conversation-titles-validation ()
  (should
   (equal
    (skiff--llm-parse-conversation-titles
     "{\"conversation-title\":\"C\",\"message-titles\":[\"U\",null]}"
     2 t)
    '("C" "U")))
  (dolist (text
           '("{\"conversation-title\":\"C\",\"message-titles\":[]}"
             "{\"conversation-title\":\"\",\"message-titles\":[\"U\"]}"
             "{\"conversation-title\":\"C\",\"message-titles\":[null]}"
             "{\"conversation-title\":\"C\",\"message-titles\":[\"a\\nb\"]}"))
    (with-temp-buffer
      (markdown-mode)
      (insert "# Conversation\n\n## User\n\nhi\n")
      (let ((start (copy-marker (point-min)))
            (end (copy-marker (point-max) t))
            (before (buffer-string)))
        (should-error
         (skiff--conversation-set-all-titles
          start end 1
          (skiff--llm-parse-conversation-titles text 1 nil)))
        (should (equal before (buffer-string)))))))

(ert-deftest skiff-conversation-titles-changed-count ()
  (with-temp-buffer
    (markdown-mode)
    (insert "# Conversation\n\n## User\n\nhi\n")
    (let ((start (copy-marker (point-min)))
          (end (copy-marker (point-max) t)))
      (goto-char (point-max))
      (insert "\n## Assistant\n\nAdded while waiting.\n")
      (let ((before (buffer-string)))
        (should-error
         (skiff--conversation-set-all-titles start end 1 '("C" "U")))
        (should (equal before (buffer-string)))))))

(ert-deftest skiff-normalize-preserves-fenced-code ()
  (dolist
      (text
       (list
        "Paragraph.\n\n```\n- Foo\n```"
        (concat "1. See the following code:\n"
                "   ```json\n"
                "   {\n"
                "     \"foo\": \"bar\"\n"
                "   }\n"
                "   ```\n"
                "   The code has such and such effect.")
        "Paragraph.\n\n~~~text\n- Foo\n~~~"
        "````markdown\n```\n- Foo\n```\n````"))
    (dolist (enabled '(nil t))
      (dolist (newline '("" "\n"))
        (dolist (markers '(nil t))
          (with-temp-buffer
            (delay-mode-hooks (markdown-mode))
            (setq-local markdown-fontify-code-blocks-natively nil)
            (let* ((prefix "# Conversation\n\n## Assistant\n\n")
                   (suffix "\n\n## User\n\nUntouched.\n")
                   (body (concat text newline))
                   (expected (concat prefix body suffix))
                   (fill-column 70)
                   (auto-fill-function
                    (when enabled #'do-auto-fill)))
              (insert prefix)
              (let ((beg (point)))
                (insert body)
                (let ((end (point)))
                  (insert suffix)
                  (skiff--conversation-normalize
                   (if markers (copy-marker beg) beg)
                   (if markers (copy-marker end t) end))))
              (should
               (equal expected
                      (buffer-substring-no-properties
                       (point-min) (point-max)))))))))))

(ert-deftest skiff-normalize-fills-prose-around-list-code ()
  (with-temp-buffer
    (delay-mode-hooks (markdown-mode))
    (setq-local markdown-fontify-code-blocks-natively nil)
    (let* ((before
            (concat "1. This introductory sentence has enough words "
                    "to require wrapping before the code."))
           (code "   ```text\n   # Literal heading\n   - Foo\n   ```\n")
           (after
            (concat "   This concluding sentence has enough words "
                    "to require wrapping after the code."))
           (suffix "\n\n## User\n\nUntouched.\n")
           (fill-column 40)
           (auto-fill-function #'do-auto-fill))
      (insert "# Conversation\n\n## Assistant\n\n")
      (let ((beg (point)))
        (insert "# Heading\n\n" before "\n" code after)
        (let ((end (point)))
          (insert suffix)
          ;; Integer bounds must survive heading demotion.
          (skiff--conversation-normalize beg end)))
      (let ((result (buffer-substring-no-properties
                     (point-min) (point-max))))
        (should (string-search "### Heading\n" result))
        (should (string-search code result))
        (should-not (string-search before result))
        (should-not (string-search after result))
        (should (string-suffix-p suffix result))))))

(ert-deftest skiff-message-metadata-extraction ()
  (dolist (metadata
           '(""
             "<!-- skiff:message-metadata -->\n\
Private usage text.\n<!-- /skiff:message-metadata -->\n\n"))
    (with-temp-buffer
      (markdown-mode)
      (insert "# Conversation\n\n## User\n\n" metadata
              "Question\n\n## Assistant\n\n" metadata "Answer\n")
      (goto-char (point-min))
      (should (equal (skiff--conversation-get-messages)
                     '("Question" "Answer"))))))

(ert-deftest skiff-message-usage-optional-totals ()
  (let* ((answer '(:kind answer :input-tokens 10))
         (titles '(:kind titles :input-tokens 4))
         (columns '(kind input-tokens)))
    (should-not
     (string-search
      "Known total"
      (skiff--usage-render (list answer) columns t)))
    (should
     (string-search
      "Known total"
      (skiff--usage-render (list answer titles) columns)))
    ;; Existing conversation rendering still includes single-row totals.
    (should
     (string-search
      "Known total"
      (skiff--usage-render (list answer) columns)))))

(ert-deftest skiff-shell-command-copy-smoke ()
  (dolist (shell '("/bin/bash" "/bin/sh" "/unknown-shell"))
    (dolist (enabled '(nil t))
      (with-temp-buffer
        (let ((shell-file-name shell)
              (skiff-copy-shell-command enabled)
              (inhibit-message t)
              (message-log-max nil)
              (language
               (cdr (assoc shell '(("/bin/bash" . "bash")
                                   ("/bin/sh" . "sh")))))
              copied)
          ;; Simulate output preparation, then async mode initialization.
          (skiff--capture-shell-command
           (lambda (_command &rest _args)
             (skiff--note-shell-output-buffer #'erase-buffer)
             (delay-mode-hooks (fundamental-mode))
             (insert "result\n"))
           "date \t& \t")
          (should (equal skiff--shell-command-text
                         (when enabled "date")))
          (should (equal skiff--shell-command-language
                         (when enabled language)))
          (cl-letf (((symbol-function 'kill-new)
                     (lambda (text &rest _) (setq copied text)))
                    ((symbol-function 'skiff--markdown-gfm-language)
                     (lambda (&optional _) "text")))
            (dolist (omit '(nil t))
              (skiff-copy-code-as-kill nil nil omit)
              (should
               (equal
                copied
                (concat
                 "### `" (buffer-name) "`\n\n"
                 (when enabled
                   (concat
                    "Command:\n\n```"
                    (unless omit language)
                    "\ndate\n```\n\nOutput:\n\n"))
                 "```" (unless omit "text") "\nresult\n```\n"))))
            ;; Region copies must not acquire command context.
            (skiff-copy-code-as-kill (point-min) (point-max))
            (should (equal copied "```text\nresult\n```\n"))
            ;; Disabling the option also hides already-captured context.
            (let ((skiff-copy-shell-command nil))
              (skiff-copy-code-as-kill)
              (should
               (equal copied
                      (concat "### `" (buffer-name)
                              "`\n\n```text\nresult\n```\n")))))
          (should (equal (buffer-string) "result\n")))))))

(ert-deftest skiff-summary-title-paths ()
  (dolist (command '(skiff-generate-conversation-titles skiff-send))
    (dolist (enabled '(nil t))
      (with-temp-buffer
        (markdown-mode)
        (insert "# Old\n\n**Summary** Old summary.\n\n"
                "Notes stay.\n\n## User\n\nQuestion\n")
        (goto-char (point-min))
        (let ((skiff-generate-conversation-summary enabled)
              (skiff-generate-titles t)
              (skiff-log-usage nil)
              (skiff-normalize-responses nil)
              (inhibit-message t)
              (message-log-max nil)
              (summary "New summary."))
          (cl-letf
              (((symbol-function 'skiff--llm-provider)
                (lambda () 'test-provider))
               ((symbol-function 'skiff--llm-context)
                (lambda () nil))
               ((symbol-function 'llm-chat-streaming)
                (lambda (_provider _prompt _partial success &rest _)
                  (funcall success "Answer")))
               ((symbol-function 'llm-chat-async)
                (lambda (_provider _prompt success &rest _)
                  (funcall
                   success
                   (json-encode
                    `((conversation-title . "Conversation")
                      (user-title . "Question")
                      (assistant-title . "Answer")
                      (message-titles . ["Question"])
                      (conversation-summary . ,summary)))))))
            (funcall command)
            (setq summary "Latest summary.")
            (funcall command)
            (should-not skiff--request-token)
            (should
             (string-search
              (if enabled
                  "**Summary** Latest summary.\n\n"
                "**Summary** Old summary.\n\n")
              (buffer-string)))
            (should (string-search "Notes stay.\n\n" (buffer-string)))
            (should (= (count-matches "^\\*\\*Summary\\*\\*"
                                      (point-min) (point-max))
                       1))))))))

(ert-deftest skiff-register-copy-formats ()
  (with-temp-buffer
    (insert "Content\n")
    (let ((register-alist nil)
          (kill-ring '("Keep"))
          (kill-ring-yank-pointer nil)
          (inhibit-message t)
          (message-log-max nil))
      (dolist (pair
               '((skiff-copy-code-as-kill . skiff-copy-code-to-register)
                 (skiff-copy-preformatted-as-kill
                  . skiff-copy-preformatted-to-register)
                 (skiff-copy-quote-as-kill . skiff-copy-quote-to-register)))
        (dolist (regionp '(nil t))
          (let ((beg (when regionp (point-min)))
                (end (when regionp (point-max))))
            (funcall (car pair) beg end)
            (let ((expected (car kill-ring))
                  (before kill-ring))
              (set-register ?s "Replace me")
              (cl-letf (((symbol-function 'kill-new)
                         (lambda (&rest _) (ert-fail "Called kill-new"))))
                (funcall (cdr pair) ?s beg end))
              (should (equal (get-register ?s) expected))
              (should (eq kill-ring before)))))))))
