;;; earwig-test.el --- Tests for Earwig  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 thndrbrrr

;; Author: thndrbrrr <thndrbrrr@gmail.com>
;; URL: https://github.com/thndrbrrr/earwig
;; Assisted-by: Claude:claude-opus-5-5

;; This file is not part of GNU Emacs.

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Run from the repository, with phony.el and simulacrum on the load
;; path (here installed by package.el):
;;
;;   emacs -Q --batch -L . \
;;     --eval '(progn (package-initialize) (require (quote phony)))' \
;;     -l test/earwig-test.el -f ert-run-tests-batch-and-exit
;;
;; `earwig-test-stream' streams speech made by macOS's say through the
;; Orukeet server; it's skipped unless sox, say and the server are there.

;;; Code:

(require 'ert)
(require 'org)
(require 'earwig)

(defmacro earwig-test-buffer (text mode &rest body)
  "Run BODY in a buffer in MODE with TEXT, point where TEXT has a |.
Return the buffer's text afterwards."
  (declare (indent 2))
  `(with-temp-buffer
     (insert ,text)
     (funcall ,mode)
     (goto-char (point-min))
     (when (search-forward "|" nil t)
       (delete-char -1))
     ,@body
     (buffer-string)))

(defmacro earwig-test-corrections (corrections &rest body)
  "Run BODY with CORRECTIONS and none learned yet; return BODY's value.
Learned ones are saved to a temporary `custom-file'."
  (declare (indent 1))
  `(let* ((earwig-corrections ,corrections)
          (earwig-corrections-commands nil)
          (earwig-corrections-learned nil)
          (earwig-corrections-commands-learned nil)
          (custom-file (make-temp-file "earwig-test-" nil ".el"))
          ;; Customize saves nothing under emacs -Q otherwise
          (user-init-file custom-file))
     (unwind-protect
         (progn ,@body)
       (delete-file custom-file))))

(defmacro earwig-test-with-rules (names &rest body)
  "Run BODY, then remove the Phony rules NAMES it defines."
  (declare (indent 1))
  `(unwind-protect
       (progn ,@body)
     (dolist (name ',names)
       (phony-remove-rule name))))

(defun earwig-test-target (spec)
  "Return the `earwig-target' with SPEC."
  (earwig--target-make spec))

(defun earwig-test-command (text mode command)
  "Return TEXT in MODE after the voice COMMAND, point where TEXT has a |."
  (let ((inhibit-message t))
    (earwig-test-buffer text mode (earwig-run-command command))))

;;;; Cleaning up dictation

(ert-deftest earwig-test-fillers ()
  (should (equal (earwig-remove-fillers "Um, so I think, uh, we should go.")
                 "So I think we should go.")))

(ert-deftest earwig-test-corrections ()
  (earwig-test-corrections '(("Maggot" . "Magit") ("in it yell" . "init.el"))
    (should (equal (earwig-apply-corrections "open maggot and in it yell")
                   "open Magit and init.el"))
    ;; Learned ones win for the same wrong
    (let ((earwig-corrections-learned '(("maggot" . "magit-status"))))
      (should (equal (earwig-apply-corrections "Maggot") "Magit-status")))))

(ert-deftest earwig-test-corrections-commands ()
  (earwig-test-corrections nil
    (let ((earwig-corrections-commands '(("kut" . "cut")))
          (earwig-wake-word-commands t)
          (earwig--mode 'dictate))
      (should (equal (earwig-find-command "Kut that.")
                     `(earwig-say-edit cut ,(earwig-test-target '(that)))))
      ;; Only when the command as said reads as none
      (earwig-test-with-rules (earwig-test-find-note)
        (phony-defun earwig-test-find-note ("find note" (name earwig-text))
          (ignore name))
        (should (equal (earwig-find-command "Find note Kut.") '(earwig-test-find-note "Kut"))))
      ;; Not in dictation, around a command or not
      (should (equal (earwig-apply-corrections "Kut said hi.") "Kut said hi."))
      (should (equal (earwig-test-buffer "|" #'fundamental-mode
                       (insert (earwig--process-text "Kut said hi." (current-buffer) (point))))
                     "Kut said hi.")))))

;;;; Choosing from a list

(ert-deftest earwig-test-choose-numbers ()
  (should (equal (earwig--choose-parse-numbers '("2")) '(2)))
  (should (equal (earwig--choose-parse-numbers '("1" "3" "and" "5")) '(1 3 5)))
  (should (equal (earwig--choose-parse-numbers '("one" "and" "three")) '(1 3)))
  (should (equal (earwig--choose-parse-numbers '("twenty" "one" "four")) '(21 4)))
  (should (equal (earwig--choose-parse-numbers '("to")) '(2)))
  (should-error (earwig--choose-parse-numbers '("lots")) :type 'user-error))

(ert-deftest earwig-test-choose ()
  (let ((inhibit-message t)
        chosen)
    (with-temp-buffer
      (let ((origin (current-buffer)))
        ;; One
        (earwig-choose "Pick" '("apple" ("Banana" . banana) "cherry")
                       (lambda (value) (setq chosen (list value (current-buffer)))))
        (should (earwig-choose-open-p))
        (should-not (earwig-choose-open-p t))
        (with-current-buffer earwig--choose-buffer
          (should (string-match-p "^  2  Banana$" (buffer-string))))
        (should-error (earwig-choose-numbers '(4)) :type 'user-error)
        (should-error (earwig-choose-numbers '(1 2)) :type 'user-error)
        (earwig-run-command "number two")
        (should (equal chosen (list 'banana origin)))
        (should-not (earwig-choose-open-p))
        (should-not (get-buffer earwig--choose-buffer))
        ;; Several
        (setq chosen nil)
        (set-buffer origin)
        (earwig-choose "Pick" '("apple" "banana" "cherry") (lambda (values) (setq chosen values))
                       :multiple t)
        (earwig-run-command "choose 3 and 1")
        (should (equal (earwig--choice-marked earwig--choice) '(1 3)))
        (with-current-buffer earwig--choose-buffer
          (should (string-match-p "^  1 \\[x\\] apple$" (buffer-string)))
          (should (string-match-p "^  2 \\[ \\] banana$" (buffer-string))))
        (earwig-run-command "choose one")
        (should (equal (earwig--choice-marked earwig--choice) '(3)))
        (earwig-run-command "uncheck all")
        (should-not (earwig--choice-marked earwig--choice))
        ;; Check marks, uncheck unmarks, toggle does either
        (earwig-run-command "check 1 and 2")
        (earwig-run-command "check 2")
        (should (equal (sort (copy-sequence (earwig--choice-marked earwig--choice)) #'<) '(1 2)))
        (earwig-run-command "uncheck 1")
        (earwig-run-command "uncheck 3")
        (should (equal (earwig--choice-marked earwig--choice) '(2)))
        (earwig-run-command "toggle 2 and 3")
        (should (equal (earwig--choice-marked earwig--choice) '(3)))
        (earwig-run-command "check all")
        (should (equal (sort (copy-sequence (earwig--choice-marked earwig--choice)) #'<) '(1 2 3)))
        (earwig-run-command "clear choices")
        (should-not (earwig--choice-marked earwig--choice))
        ;; "clear selection" is the region's, not the list's
        (earwig-run-command "check 1")
        (earwig-run-command "clear selection")
        (should (equal (earwig--choice-marked earwig--choice) '(1)))
        (earwig-run-command "choose none")
        (should-error (earwig-choose-done) :type 'user-error)
        (earwig-run-command "choose all")
        (earwig-run-command "done")
        (should (equal chosen '("apple" "banana" "cherry")))
        ;; Closed, nothing's chosen
        (setq chosen 'none)
        (set-buffer origin)
        (earwig-choose "Pick" '("apple") (lambda (value) (setq chosen value)))
        (earwig-run-command "close choices")
        (should (eq chosen 'none))
        (should-not (earwig-choose-open-p))
        (should-error (earwig-choose-numbers '(1)) :type 'user-error)))))

;;;; Fixing a misheard command

(ert-deftest earwig-test-fix-guesses ()
  (let ((guesses (earwig--fix-guesses "sell it last sentence")))
    (should (equal (car guesses) '("select last sentence" . earwig-say-edit)))
    (should-not (seq-find (lambda (guess) (get (cdr guess) 'earwig-fix-skip)) guesses)))
  (should (equal (car (earwig--fix-guesses "guru line 5")) '("go to line 5" . earwig-say-goto-line))))

(ert-deftest earwig-test-fix-pairs ()
  (let ((pairs (lambda (heard meant)
                 (earwig--fix-pairs (split-string heard) (split-string meant)
                                    (earwig--fix-filled (earwig--reading meant t))))))
    (should (equal (funcall pairs "sell it last sentence" "select last sentence")
                   '((("sell it" . "select")))))
    ;; Numbers are free text
    (should (equal (funcall pairs "go too line 40" "go to line 40") '((("too" . "to")))))
    (should (equal (funcall pairs "go to line forty" "go to line 40") '(nil ("forty" . "40"))))
    ;; A word left out takes the next one along
    (should (equal (funcall pairs "to line 3" "go to line 3") '((("to" . "go to")))))
    (earwig-test-with-rules (earwig-test-find-note)
      (phony-defun earwig-test-find-note ("find note" (name earwig-text))
        (ignore name))
      (should (equal (funcall pairs "find nose kat" "find note cat")
                     '((("nose" . "note")) ("kat" . "cat")))))))

(ert-deftest earwig-test-command-corrections-learned ()
  (earwig-test-corrections nil
    ;; For one command, only where it then reads as that one
    (setq earwig-corrections-commands-learned '(("zap" "go to" earwig-say-goto-line)))
    (should (equal (earwig-find-command "zap line 3") '(earwig-say-goto-line 3)))
    (setq earwig-corrections-commands-learned '(("zap" "go to" earwig-say-edit)))
    (should-not (earwig-find-command "zap line 3"))
    ;; For all commands
    (setq earwig-corrections-commands-learned '(("zap" "go to" nil)))
    (should (equal (earwig-find-command "zap line 3") '(earwig-say-goto-line 3)))
    ;; Not in dictation
    (should (equal (earwig-apply-corrections "zap") "zap"))))

(ert-deftest earwig-test-fix-command ()
  (earwig-test-corrections nil
    (let ((inhibit-message t)
          (sentence-end-double-space nil)
          (transient-mark-mode t))
      (earwig-test-buffer "One. Two three.|" #'text-mode
        (set-window-buffer (selected-window) (current-buffer))
        (earwig-run-command "sell it last sentence")
        (should (equal (car earwig--unread-command) "sell it last sentence"))
        ;; "fix command" takes the last one that read as none
        (earwig-run-command "fix command")
        (should (string-match-p "sell it last sentence"
                                (earwig--choice-title earwig--choice)))
        (should (equal (cdar (earwig--choice-items earwig--choice)) "select last sentence"))
        (earwig-run-command "choose 1")
        (should (string-match-p "\"sell it\" → \"select\""
                                (earwig--choice-title earwig--choice)))
        (should (equal (mapcar #'cdr (earwig--choice-items earwig--choice))
                       '(earwig-say-edit all run)))
        (earwig-run-command "choose 1")
        (should (equal earwig-corrections-commands-learned
                       '(("sell it" "select" earwig-say-edit))))
        ;; It ran
        (should (use-region-p))
        (should (equal (buffer-substring (region-beginning) (region-end)) "Two three."))
        (should-not earwig--unread-command)
        (should (equal (car (earwig-find-command "sell it last sentence")) 'earwig-say-edit))
        ;; Said after it, without one failing first
        (should (equal (earwig-find-command "fix command go too top")
                       '(earwig-say-fix-command-as "go too top")))
        ;; Not one that reads
        (should-error (earwig-fix-command "go to top") :type 'user-error)
        (earwig-choose-close t)))))

(ert-deftest earwig-test-spoken-format ()
  (let ((format (lambda (text) (substring-no-properties (earwig-apply-format text)))))
    (should (equal (funcall format "Hello comma world period") "Hello, world."))
    (should (equal (funcall format "See you tomorrow, period.") "See you tomorrow."))
    (should (equal (funcall format "A literal period of time.") "A period of time."))
    (should (equal (funcall format "Call open paren maybe close paren now.")
                   "Call (maybe) now."))
    (should (equal (funcall format "Call open parent maybe close parent now.")
                   "Call (maybe) now."))
    (let ((earwig-spoken-format (cons '(punct "," "coma") earwig-spoken-format)))
      (should (equal (funcall format "Yes coma no.") "Yes, no.")))
    ;; Breaks and "new sentence" only after a pause
    (should (equal (funcall format "That is all, new paragraph. Next one.")
                   "That is all\n\nNext one."))
    (should (equal (funcall format "New line. Next one.") "\nNext one."))
    (should (equal (funcall format "Done period new line next") "Done.\nNext"))
    (should (equal (funcall format "We need a new line here.") "We need a new line here."))
    (should (equal (funcall format "Start a new sentence here.") "Start a new sentence here."))
    (should (equal (funcall format "Start a new paragraph, new paragraph. Here.")
                   "Start a new paragraph\n\nHere."))
    (should (equal (funcall format "Literal new line. Here.") "new line. Here."))))

(ert-deftest earwig-test-fit-to-context ()
  (should (equal (earwig-test-buffer "We went |home" #'fundamental-mode
                   (insert (earwig-fit-to-context "To the store." (current-buffer) (point))))
                 "We went to the store home"))
  ;; A sentence ends before markup that closes after its period
  (dolist (markup '("*" "**" "/" "=" "_"))
    (should (equal (earwig-test-buffer (format "%sDone.%s|" markup markup) #'fundamental-mode
                     (insert (earwig-fit-to-context "Next one." (current-buffer) (point))))
                   (format "%sDone.%s Next one." markup markup))))
  (should (equal (earwig-test-buffer "a *b*|" #'fundamental-mode
                   (insert (earwig-fit-to-context "Next one." (current-buffer) (point))))
                 "a *b* next one.")))

;; Dictation at a heading or item, in Org
(defun earwig-test-title (before text &optional after)
  "Return BEFORE with TEXT dictated after it, and AFTER after that, in Org."
  (earwig-test-buffer (concat before "|" after) #'org-mode
    (insert (earwig--process-text text (current-buffer) (point)))))

(ert-deftest earwig-test-fit-titles ()
  ;; A heading starts with a capital, after a TODO keyword and priority too
  (should (equal (earwig-test-title "* TODO " "Buy milk.") "* TODO Buy milk"))
  (should (equal (earwig-test-title "** DONE [#A] " "buy milk.") "** DONE [#A] Buy milk"))
  (should (equal (earwig-test-title "* TODO " "Buy milk." "  :shop:") "* TODO Buy milk  :shop:"))
  ;; A heading and a checkbox item have no period of Orukeet's, but
  ;; keep one that's said, a question mark, and more than one sentence
  (should (equal (earwig-test-title "* " "Buy milk, period.") "* Buy milk."))
  (should (equal (earwig-test-title "* " "Is it ready?") "* Is it ready?"))
  (should (equal (earwig-test-title "* " "Call Bob. He's waiting.") "* Call Bob. He's waiting."))
  (should (equal (earwig-test-title "* Call Bob. " "He's waiting.") "* Call Bob. He's waiting."))
  (should (equal (earwig-test-title "* Release 2.0" " and more.") "* Release 2.0 and more"))
  ;; A segment going on with the title
  (should (equal (earwig-test-title "* Buy milk" "And eggs.") "* Buy milk and eggs"))
  (should (equal (earwig-test-title "- [ ] " "buy milk.") "- [ ] Buy milk"))
  ;; Other items keep it, and get a capital, unless the word has its own
  (should (equal (earwig-test-title "- " "buy milk.") "- Buy milk."))
  (should (equal (earwig-test-title "1. " "iPhone case.") "1. iPhone case."))
  ;; Elsewhere, the capital is up to Orukeet
  (should (equal (earwig-test-title "Done.\n" "buy milk.") "Done.\nbuy milk."))
  (should (equal (earwig-test-title "* TODOS " "list.") "* TODOS list")))

(ert-deftest earwig-test-fit-quotes ()
  (let ((fit (lambda (before text)
               (earwig-test-buffer before #'text-mode
                 (goto-char (point-max))
                 (let* ((text (earwig-apply-format text nil (current-buffer) (point)))
                        (pos (earwig-absorb-before text (current-buffer) (point))))
                   (goto-char pos)
                   (insert (earwig-fit-to-context text (current-buffer) pos))))))
        (earwig-curly-quotes t))
    ;; No space after an opening quote, and a capital where it starts a sentence
    (should (equal (funcall fit "“" "Hello there.") "“Hello there."))
    (should (equal (funcall fit "He said, “" "Hello there.") "He said, “Hello there."))
    (should (equal (funcall fit "the so-called “" "Experts.") "the so-called “experts."))
    (should (equal (funcall fit "He said \"" "hello") "He said \"hello"))
    ;; After a closing quote, a new sentence only after a period
    (should (equal (funcall fit "“Hi,” " "He said.") "“Hi,” he said."))
    (should (equal (funcall fit "“Some people!” " "Exclaimed Frodo.") "“Some people!” exclaimed Frodo."))
    (should (equal (funcall fit "“He is resting.” " "He left.") "“He is resting.” He left."))
    ;; Spoken quotes and apostrophes curled
    (should (equal (funcall fit "" "Open quote, hello there, comma close quote he said.")
                   "“Hello there,” he said."))
    (should (equal (funcall fit "Then he said, " "Open quote. Don't go. Close quote.")
                   "Then he said, “Don’t go.”"))
    (should (equal (funcall fit "" "Open single quote I may come, comma close single quote he said.")
                   "‘I may come,’ he said."))
    (let ((earwig-curly-quotes nil))
      (should (equal (funcall fit "" "Open quote, don't go, close quote.") "\"Don't go.\"")))
    ;; "quote" closes a quote open in the paragraph, else opens one
    (should (equal (funcall fit "" "Quote fiddlesticks exclamation mark quote he snapped.")
                   "“Fiddlesticks!” he snapped."))
    (should (equal (funcall fit "“Fiddlesticks!" "Quote. He snapped.")
                   "“Fiddlesticks!” he snapped."))
    (should (equal (funcall fit "“Hello,” he said. " "Quote. How are you? Quote.")
                   "“Hello,” he said. “How are you?”"))
    (should (equal (funcall fit "“First.”\n\n" "Quote second period quote")
                   "“First.”\n\n“Second.”"))
    (should (equal (funcall fit "‘I don’t know" "Single quote, he said.")
                   "‘I don’t know,’ he said."))
    ;; "new sentence" gives the word after a capital
    (should (equal (funcall fit "" "Quote fiddlesticks exclamation mark quote new sentence he snapped.")
                   "“Fiddlesticks!” He snapped."))
    (should (equal (funcall fit "“Fiddlesticks!”" "New sentence. He snapped.")
                   "“Fiddlesticks!” He snapped."))
    ;; Orukeet's punctuation goes inside a closing quote, spoken punctuation wins
    (should (equal (funcall fit "" "Kurt said comma quote it will be painful for her quote.")
                   "Kurt said, “It will be painful for her.”"))
    (should (equal (funcall fit "Kurt said, “It will be painful for her." "Quote.")
                   "Kurt said, “It will be painful for her.”"))
    (should (equal (funcall fit "“It will be painful for her" "Quote.")
                   "“It will be painful for her.”"))
    (should (equal (funcall fit "" "Quote. Only one thing is clear to me, comma quote, said Otho continue, quote, and that is that you are doing well out of it.")
                   "“Only one thing is clear to me,” said Otho, “and that is that you are doing well out of it."))
    ;; "continue quote" opens one after a comma, with no capital
    (should (equal (funcall fit "" "Quote I may be able comma quote he said continue quote to tell you.")
                   "“I may be able,” he said, “to tell you."))
    (dolist (before '("“I may,” he said." "“I may,” he said" "“I may,” he said, "))
      (should (equal (funcall fit before "Continue quote. To tell you.")
                     "“I may,” he said, “to tell you."))))
  ;; Curly where electric-quote-mode would curl what's typed
  (let ((earwig-curly-quotes 'electric))
    (with-temp-buffer
      (text-mode)
      (should-not (earwig--curly-quotes-p (point)))
      (electric-quote-local-mode 1)
      (should (earwig--curly-quotes-p (point))))))

(ert-deftest earwig-test-correct ()
  (earwig-test-corrections nil
    (let ((inhibit-message t))
      (should (equal (earwig-test-buffer "open maggot" #'fundamental-mode
                       (earwig-correct 6 12 "Magit"))
                     "open Magit"))
      (should (equal earwig-corrections-learned '(("maggot" . "Magit"))))
      (earwig-test-buffer "open maggot" #'fundamental-mode
        (earwig-correct 6 12 "magit"))
      (should (equal earwig-corrections-learned '(("maggot" . "magit"))))
      (should (with-temp-buffer
                (insert-file-contents custom-file)
                (search-forward "(earwig-corrections-learned '((\"maggot\" . \"magit\")))" nil t))))))

;;;; Commands

(ert-deftest earwig-test-find-command ()
  (should (equal (earwig-find-command "Delete last two words.")
                 `(earwig-say-edit delete ,(earwig-test-target '(units (last 2) "word" nil nil)))))
  (should (equal (earwig-find-command "go to line forty two") '(earwig-say-goto-line 42)))
  (should (equal (earwig-find-command "go to line 42") '(earwig-say-goto-line 42)))
  (should (equal (earwig-find-command "What can I say?") '(earwig-say-help)))
  (should-not (earwig-find-command "nonsense blah"))
  ;; Two commands are no one command
  (should-not (earwig-find-command "go to top paste")))

(ert-deftest earwig-test-user-commands ()
  "Phony rules of your own are commands, and win over Earwig's for the same words."
  (earwig-test-with-rules (earwig-test-close earwig-test-remind)
    (phony-defun earwig-test-close ("close" (? "buffer"))
      "Close it my way."
      (ignore))
    (should (equal (earwig-find-command "Close buffer.") '(earwig-test-close)))
    ;; Earwig's rules for parts of commands, and its dates
    (phony-defun earwig-test-remind ("remind me" (? (time earwig-when)) "to" (task earwig-text))
      (list time task))
    (should (equal (earwig-find-command "Remind me on Friday to call mum")
                   '(earwig-test-remind "on friday" "call mum")))
    (should (equal (earwig-find-commands "go to top remind me to call mum")
                   '(("go to top" earwig-say-top)
                     ("remind me to call mum" earwig-test-remind nil "call mum"))))
    ;; "what can I say" shows them
    (let ((inhibit-message t))
      (save-window-excursion
        (earwig-cmd-help)
        (with-current-buffer "*Voice commands*"
          (should (string-search "remind me [TIME] to TASK" (buffer-string)))
          (should (string-search "Close it my way." (buffer-string))))))))

(ert-deftest earwig-test-find-commands ()
  (should (equal (earwig-find-commands
                  "Format bold results, and then select the last sentence and then cut that. And then go to bottom, and then paste.")
                 `(("Format bold results" earwig-say-format bold
                    ,(earwig-test-target '(words "results")))
                   ("select the last sentence" earwig-say-edit select
                    ,(earwig-test-target '(units (last 1) "sentence" nil nil)))
                   ("cut that." earwig-say-edit cut ,(earwig-test-target '(that)))
                   ("go to bottom" earwig-say-bottom)
                   ("paste." earwig-say-paste))))
  ;; Split only where every part is a command
  (should (equal (earwig-find-commands "replace and then with so")
                 '(("replace and then with so" earwig-say-replace "and then" "so" nil nil))))
  (should-not (earwig-find-commands "nonsense and then blah"))
  ;; Without "and then" too
  (should (equal (mapcar #'car (earwig-find-commands
                                "select last sentence cut that go to bottom paste"))
                 '("select last sentence" "cut that" "go to bottom" "paste")))
  ;; Free text that can't be checked runs to the end, or to "and then"
  (should (equal (earwig-find-commands "search budget go to top")
                 '(("search budget go to top" earwig-say-search "budget go to top"))))
  (should (equal (mapcar #'car (earwig-find-commands "search budget and then go to top"))
                 '("search budget" "go to top")))
  ;; Parts of the buffer before words, and a scope before more words
  (should (equal (earwig-find-commands "replace one with two in this paragraph")
                 `(("replace one with two in this paragraph" earwig-say-replace "one" "two"
                    ,(earwig-test-target '(units (this) "paragraph" nil nil)) nil))))
  (should (equal (earwig-find-commands "meow in the last two sentences")
                 nil))
  (should (equal (cdar (earwig-find-commands "copy meow in the last two sentences"))
                 `(earwig-say-edit copy
                                   ,(earwig-test-target
                                     `(in ,(earwig-test-target '(words "meow"))
                                          ,(earwig-test-target '(units (last 2) "sentence" nil nil))))))))

(ert-deftest earwig-test-run-commands-by-buffer ()
  "Which reading runs depends on what's in the buffer then."
  ;; "budget cut that" isn't there: select budget, then cut that
  (should (equal (earwig-test-command "The budget is final.|" #'text-mode
                                      "select budget cut that")
                 "The is final."))
  ;; It is: one command, select it all
  (should (equal (earwig-test-buffer "The budget cut that we made.|" #'text-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "select budget cut that"))
                   (should (equal (buffer-substring (region-beginning) (region-end))
                                  "budget cut that")))
                 "The budget cut that we made."))
  ;; A pause splits them, even then
  (should (equal (earwig-test-command "The budget cut that we made.|" #'text-mode
                                      "Select budget. Cut that.")
                 "The cut that we made."))
  ;; "with" is split at the first place where there's something to replace
  (should (equal (earwig-test-command "Tea with milk.|" #'text-mode
                                      "replace tea with milk with coffee")
                 "Milk with coffee with milk."))
  (should (equal (earwig-test-command "Some tea.|" #'text-mode
                                      "replace coffee with milk with tea")
                 "Some tea."))
  ;; Each command against the buffer as the one before left it
  (should (equal (earwig-test-buffer "one two three|" #'text-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "cut last word go to top paste select three"))
                   ;; "three" is only there again once pasted
                   (should (equal (buffer-substring (region-beginning) (region-end)) "three")))
                 "three one two"))
  ;; A number that doesn't parse says so
  (with-temp-buffer
    (let (said)
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (setq said (apply #'format-message format args)))))
        (earwig-run-command "go to line lots"))
      (should (equal said "Voice command \"go to line lots\" failed: \
Can’t parse number \"lots\": \"lots\" is no number")))))

(ert-deftest earwig-test-chain-words-custom ()
  (let ((earwig-chain-words '("then")))
    (should (equal (mapcar #'car (earwig-find-commands "search budget then go to top"))
                   '("search budget" "go to top"))))
  (should (equal (mapcar #'car (earwig-find-commands "search budget then go to top"))
                 '("search budget then go to top"))))

(ert-deftest earwig-test-cancel-words ()
  (should (equal (earwig--strip-cancel-word "Select last sentence and then cut that, cancel.")
                 '("Select last sentence and then cut that" . "cancel")))
  (should (equal (earwig--strip-cancel-word "Save, never mind.") '("Save" . "never mind")))
  (should (equal (earwig--strip-cancel-word "Never mind.") '("" . "Never mind")))
  (should-not (earwig--strip-cancel-word "Cancel the meeting."))
  (should-not (earwig--strip-cancel-word "No cancellation"))
  (let ((ran nil))
    (cl-letf (((symbol-function 'run-at-time)
               (lambda (_time _repeat function &rest args) (setq ran (cons function args))))
              ((symbol-function 'message) #'ignore))
      (with-temp-buffer
        ;; With a command key, a wake word said anyway is dropped
        (let ((earwig--mode 'command))
          (should-not (earwig--process-text "Zelda, go to top." (current-buffer) 1))
          (should (equal (cadr ran) "go to top."))
          (setq ran nil)
          (should-not (earwig--process-text "Go to top and then save, cancel." (current-buffer) 1))
          (should-not ran))
        ;; After a wake word: neither run nor dictated
        (let ((earwig--mode 'dictate)
              (earwig-wake-word-commands t))
          (should-not (earwig--process-text "Zelda, go to top, never mind." (current-buffer) 1))
          (should-not (earwig--process-text "Zelda, cancel." (current-buffer) 1))
          (should-not ran)
          ;; Without one it's dictation
          (should (equal (earwig--process-text "We had to cancel." (current-buffer) 1)
                         "We had to cancel.")))))))

(ert-deftest earwig-test-wake-word-in-dictation ()
  "A wake word in dictation isn't dictated, nor what's after it.
That's a command, run once the dictation before it is in."
  (let ((earwig-wake-word-commands t)
        (earwig-wake-words '("zelda"))
        (earwig--mode 'dictate)
        (earwig-flash nil)
        (sentence-end-double-space nil)
        (messages nil))
    (cl-letf (((symbol-function 'message)
               (lambda (format &rest args)
                 (when format (push (apply #'format-message format args) messages))))
              ((symbol-function 'run-at-time)
               (lambda (_time _repeat function &rest args) (apply function args))))
      ;; Not a command: neither run nor dictated
      (should (equal (earwig-test-buffer "|" #'text-mode
                       (earwig--insert-transcription
                        "We should stop for. Dinner on the way. Zelda John last sentence."
                        (point-marker)))
                     "We should stop for. Dinner on the way."))
      (should (string-match-p "No voice command for \"john last sentence\"" (car messages)))
      (should (equal (earwig-test-buffer "|" #'text-mode
                       (earwig--insert-transcription "Zelda, John last sentence." (point-marker)))
                     ""))
      ;; A command runs after the dictation before it
      (should (equal (earwig-test-buffer "|" #'text-mode
                       (earwig--insert-transcription
                        "We should stop for. Dinner on the way, Zelda, join last sentence."
                        (point-marker)))
                     "We should stop for dinner on the way."))
      ;; After "literal", it's dictation
      (should (equal (earwig-test-buffer "|" #'text-mode
                       (earwig--insert-transcription "I call her literal Zelda, mostly."
                                                     (point-marker)))
                     "I call her Zelda, mostly."))
      (should (equal (earwig-test-buffer "|" #'text-mode
                       (earwig--insert-transcription
                        "Literal Zelda sings. Zelda, join last sentence." (point-marker)))
                     "Zelda sings."))
      (should (equal (earwig--stream-woken-split "I call her literal Zelda.")
                     '("I call her literal Zelda." . nil)))
      (should (equal (earwig--stream-woken-split "Literal Zelda, Zelda, go to top.")
                     '("Literal Zelda." . "go to top.")))
      ;; Off, it's dictation
      (let ((earwig-wake-word-commands nil))
        (should (equal (earwig-test-buffer "|" #'text-mode
                         (earwig--insert-transcription "Zelda sings." (point-marker)))
                       "Zelda sings."))))))

(ert-deftest earwig-test-provisional-command-text ()
  (let ((earwig-command-icon ">")
        (earwig-provisional-chain-mark nil))
    (let ((text (earwig--provisional-command-text "Zelda, go to top and then sav")))
      (should (equal (substring-no-properties text) "go to top > sav"))
      ;; What isn't a command yet is grey
      (should-not (get-text-property 0 'face text))
      (should (eq (get-text-property (1- (length text)) 'face text) 'earwig-provisional)))
    ;; Said with a command key, there's no wake word, but one said anyway goes
    (should (equal (substring-no-properties (earwig--provisional-command-text "go to top" t))
                   "go to top"))
    (should (equal (substring-no-properties
                    (earwig--provisional-command-text "zelda, go to top" t))
                   "go to top"))
    ;; Cancelled: struck through
    (let ((text (earwig--provisional-command-text "go to top and then save, never mind." t)))
      (should (equal (substring-no-properties text) "go to top > save never mind"))
      (should (equal (get-text-property 0 'face text) '(:strike-through t)))
      (should (eq (get-text-property (1- (length text)) 'face text) 'earwig-mode-line-command)))))

(ert-deftest earwig-test-command-preview ()
  "A command key's recording is shown as it's said, and C-g drops it."
  (let ((file (make-temp-file "earwig-test-" nil ".wav"))
        (earwig-command-icon ">")
        shown)
    (unwind-protect
        (progn
          ;; What the recorder has written so far, after the header
          (with-temp-file file
            (set-buffer-multibyte nil)
            (insert (earwig--wav-header 0) (make-string 5 ?a)))
          (should (equal (earwig--recorded-so-far file) "aaaa"))
          (cl-letf (((symbol-function 'message)
                     (lambda (_format &rest args) (setq shown (car args)))))
            (earwig--show-command-preview "Go to top and then save.")
            (should (equal (substring-no-properties shown) "> go to top > save"))))
      (delete-file file)))
  (let ((earwig--record-process nil))
    (should-not (earwig--cancel-key-filter 'earwig-cancel-recording))))

(ert-deftest earwig-test-paste ()
  "Voice paste spaces text as dictation, and puts lines in as lines."
  (let ((sentence-end-double-space nil)
        (kill-ring nil)
        (interprogram-cut-function nil)
        (interprogram-paste-function nil))
    ;; A sentence moved before another
    (should (equal (earwig-test-command "Mercy is a premium feature. Ask about our pricing!|"
                                        #'text-mode
                                        "cut last sentence and then go before mercy and then paste")
                   "Ask about our pricing! Mercy is a premium feature."))
    ;; A word between two, but not before punctuation
    (should (equal (earwig-test-command "one three four|" #'text-mode
                                        "cut four and then go after one and then paste")
                   "one four three"))
    (should (equal (earwig-test-command "one, two|" #'text-mode
                                        "cut one and then go after two and then paste")
                   "two one"))
    ;; A line cut whole goes before the line point is in, or after it from its end
    (let ((items "- Igor owns the lightning\n- The sharks get their lasers back\n- A cat|"))
      (should (equal (earwig-test-command
                      items #'org-mode
                      "go after sharks and then cut this line and then go before Igor and then paste")
                     "- The sharks get their lasers back\n- Igor owns the lightning\n- A cat"))
      (should (equal (earwig-test-command
                      items #'org-mode
                      "go after Igor and then cut this line and then go after a cat and then paste")
                     "- The sharks get their lasers back\n- A cat\n- Igor owns the lightning\n"))
      ;; Copied, too
      (should (equal (earwig-test-command
                      items #'org-mode
                      "go after Igor and then copy this line and then go before a cat and then paste")
                     "- Igor owns the lightning\n- The sharks get their lasers back\n- Igor owns the lightning\n- A cat")))))

(ert-deftest earwig-test-paste-evil ()
  "In evil, lines cut whole are line-wise, and paste goes where \"go\" said."
  (skip-unless (require 'evil nil t))
  (let ((sentence-end-double-space nil)
        (kill-ring nil)
        (interprogram-cut-function nil)
        (interprogram-paste-function nil))
    (dolist (state '(evil-normal-state evil-insert-state))
      (with-temp-buffer
        (insert "- Igor\n- Sharks\nMercy is free. Ask us!")
        (org-mode)
        (set-window-buffer nil (current-buffer))
        (evil-local-mode 1)
        (funcall state)
        (let ((inhibit-message t))
          (earwig-run-command "go after sharks and then cut this line")
          ;; For evil's own paste too
          (should (equal (get-text-property 0 'yank-handler (car kill-ring))
                         '(evil-yank-line-handler nil t)))
          (earwig-run-command "go before Igor and then paste")
          (goto-char (point-max))
          (earwig-run-command "cut last sentence and then go before mercy and then paste"))
        (should (equal (buffer-string) "- Sharks\n- Igor\nAsk us! Mercy is free."))))))

(ert-deftest earwig-test-chain ()
  (let ((transient-mark-mode t)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-command "The results are in. Move me.|\n\nLast line." #'org-mode
                                        "format bold results and then select the last sentence and then cut that, and then go to bottom, and then paste")
                   "The *results* are in.\n\nLast line. Move me.")))
  ;; A step that fails stops the rest
  (should (equal (earwig-test-command "one two three four|" #'fundamental-mode
                                      "delete last word and then select zzz and then delete last word")
                 "one two three"))
  ;; Said after a wake word while dictating, a chain is a command too
  (let ((earwig-wake-word-commands t)
        (earwig--mode 'dictate)
        ran)
    (cl-letf (((symbol-function 'run-at-time)
               (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
      (should-not (earwig--process-text "Zelda, delete last word and then go to top."
                                          (current-buffer) (point))))
    (should (equal ran (list #'earwig--run-command-in "delete last word and then go to top."
                             (current-buffer))))))

(defmacro earwig-test-logging (&rest body)
  "Run BODY with `earwig-log' on and an empty log."
  `(let ((earwig-log t))
     (when (get-buffer earwig--log-buffer)
       (kill-buffer earwig--log-buffer))
     (unwind-protect
         (progn ,@body)
       (when (get-buffer earwig--log-buffer)
         (kill-buffer earwig--log-buffer)))))

(defun earwig-test-log-lines (&optional what)
  "Return the log's lines, without their time; only those about WHAT, if given."
  (when (get-buffer earwig--log-buffer)
    (with-current-buffer earwig--log-buffer
      (let (lines)
        (goto-char (point-min))
        (while (re-search-forward "^[0-9:.]+ \\(\\([^ ]+\\) +\\(.*\\)\\)$" nil t)
          (when (or (null what) (equal (match-string 2) what))
            (push (if what (match-string 3) (match-string 1)) lines)))
        (nreverse lines)))))

(ert-deftest earwig-test-log ()
  "The log has the time, what each line is about, and keeps faces."
  (earwig-test-logging
   (earwig--log "orukeet" "%s: %.2fs" "segment [0.00s–1.00s]" 1.0)
   (earwig--log-insert "command" (propertize "▶ go" 'face 'bold))
   (with-current-buffer earwig--log-buffer
     (should (string-match-p "\\`[0-9][0-9]:[0-9][0-9]:[0-9][0-9]\\.[0-9]\\{3\\} orukeet   segment"
                             (buffer-string)))
     (goto-char (point-min))
     (search-forward "▶")
     (should (eq (get-text-property (1- (point)) 'face) 'bold))))
  ;; Nothing when off, not even the arguments
  (let ((earwig-log nil))
    (earwig--log "x" "%s" (error "Evaluated"))
    (should-not (get-buffer earwig--log-buffer))))

;; As its provisional text shows, with a command key or after a wake word
(ert-deftest earwig-test-log-commands ()
  (let ((earwig-wake-word-commands t)
        (earwig-provisional-icons t)
        (earwig-provisional-chain-mark nil)
        (earwig-command-icon "▶"))
    (earwig-test-logging
     (cl-letf (((symbol-function 'run-at-time) #'ignore)
               ((symbol-function 'earwig--stream-command-heard) #'ignore)
               ((symbol-function 'message) #'ignore))
       (earwig-test-buffer "|" #'fundamental-mode
         (let ((earwig--mode 'dictate))
           (earwig--process-text "Zelda, select last sentence, and then cut that."
                                 (current-buffer) (point))
           ;; Dictation isn't a command
           (earwig--process-text "Hello there." (current-buffer) (point)))
         (let ((earwig--mode 'command))
           (earwig--process-text "Go to top, never mind." (current-buffer) (point)))))
     (should (equal (earwig-test-log-lines "command")
                    '("▶ select last sentence ▶ cut that" "▶ Go to top never mind")))
     (should (equal (earwig-test-log-lines "message") '("Voice command cancelled: Go to top")))
     ;; With the faces of the provisional text
     (with-current-buffer earwig--log-buffer
       (goto-char (point-min))
       (search-forward "▶ select")
       (should (eq (get-text-property (- (point) 8) 'face) 'earwig-mode-line-command))
       (search-forward "Go to top")
       (should (memq :strike-through (flatten-tree (get-text-property (1- (point)) 'face))))))))

;; As Orukeet wrote it, and what it gave
(ert-deftest earwig-test-log-transcriptions ()
  (let ((earwig-wake-word-commands t)
        (earwig--mode 'dictate))
    (earwig-test-logging
     (cl-letf (((symbol-function 'message) #'ignore)
               ((symbol-function 'run-at-time) #'ignore))
       (earwig-test-buffer "|" #'fundamental-mode
         (should (equal (earwig--process-text "Kurt said, comma quote, hi quote." (current-buffer)
                                              (point))
                        "Kurt said, \"Hi.\""))
         (should-not (earwig--process-text "Zelda, go to top." (current-buffer) (point)))
         (let ((buffer-read-only t))
           (earwig--process-text "Hi." (current-buffer) (point)))))
     (should (equal (earwig-test-log-lines "heard")
                    '("\"Kurt said, comma quote, hi quote.\" => \"Kurt said, \\\"Hi.\\\"\""
                      "\"Zelda, go to top.\" => command"
                      "\"Hi.\" => nothing inserted"))))))

(ert-deftest earwig-test-log-cleanup ()
  "Each step of the cleanup that changes what Orukeet wrote is logged."
  (let ((earwig-wake-word-commands t)
        (earwig--mode 'dictate)
        (earwig-corrections '(("moon base" . "moonbase")))
        (earwig-corrections-commands '(("guru line" . "go to line"))))
    (earwig-test-logging
     (cl-letf (((symbol-function 'message) #'ignore)
               ((symbol-function 'run-at-time) #'ignore))
       (earwig-test-buffer "It is here|\nMore." #'fundamental-mode
         (earwig--process-text "Um, the moon base, comma, is fine." (current-buffer) (point))
         (earwig--process-text "Zelda, guru line three." (current-buffer) (point))
         ;; Nothing to log for a command that needs no cleanup
         (earwig--process-text "Zelda, go to top." (current-buffer) (point)))
       (earwig-test-buffer "It is here.|" #'fundamental-mode
         (earwig--process-text "Comma, and more." (current-buffer) (point))))
     (should (equal (earwig-test-log-lines "cleanup")
                    '("filler words dropped: \"Um, the moon base, comma, is fine.\" → \"The moon base, comma, is fine.\""
                      "correction \"moon base\" => \"moonbase\": \"The moon base, comma, is fine.\" → \"The moonbase, comma, is fine.\""
                      "spoken punctuation and formatting: \"The moonbase, comma, is fine.\" → \"The moonbase, is fine.\""
                      "fitted to where it goes: \"The moonbase, is fine.\" → \" the moonbase, is fine.\""
                      "command correction \"guru line\" => \"go to line\": \"guru line three.\" → \"go to line three.\""
                      "the command corrections are used, as it reads only with them"
                      "spoken punctuation and formatting: \"Comma, and more.\" → \", and more.\""
                      "what's before it in the buffer: \"It is here.\" → \"It is here\""))))))

(ert-deftest earwig-test-parse-number ()
  (dolist (case '(("42" . 42) ("forty two" . 42) ("Forty-Two" . 42) ("forty 2" . 42)
                  ("one hundred and five" . 105) ("one hundred five" . 105)
                  ("a hundred" . 100) ("hundred" . 100) ("a thousand and one" . 1001)
                  ("two thousand and five" . 2005) ("two thousand 5" . 2005)
                  ("one hundred thousand" . 100000) ("twenty one hundred" . 2100)
                  ("nineteen hundred eighty four" . 1984)
                  ("one million two hundred thousand and three" . 1200003)
                  ("2 million" . 2000000) ("42 thousand" . 42000)
                  ("zero" . 0) ("42." . 42) ("007" . 7)
                  ;; Separators, as Orukeet writes them, or after `earwig--command-text'
                  ("1,000" . 1000) ("1 000" . 1000) ("1,234,567" . 1234567)
                  ;; Said digit by digit or in parts
                  ("one one" . 11) ("1, 1" . 11) ("two three" . 23) ("1 05" . 105)
                  ("nineteen eighty-four" . 1984) ("nineteen oh five" . 1905)
                  ("twenty twenty" . 2020) ("five twenty" . 520)
                  ;; Decimals
                  ("two point five" . 2.5) ("2.5" . 2.5) (".5" . 0.5) ("point five" . 0.5)
                  ("three point one four" . 3.14) ("two decimal zero five" . 2.05)
                  ("2.0" . 2.0)))
    (should (equal (cons (car case) (earwig-parse-number (car case))) case)))
  (dolist (case '(("lots" . "\"lots\" is no number")
                  ("minus three" . "\"minus\" is no number")
                  ("-3" . "\"-3\" is no number")
                  ("third" . "\"third\" is no number")
                  ("" . "there's no number")
                  ("five hundred hundred" . "\"hundred\" after \"hundred\"")
                  ("one thousand thousand" . "\"thousand\" after \"thousand\"")
                  ("two thousand hundred" . "\"hundred\" after \"thousand\"")
                  ("one and two" . "\"and\" after \"one\"")
                  ("one hundred and" . "nothing after \"and\"")
                  ("one hundred and and five" . "\"and\" after \"and\"")
                  ("a five" . "\"a\" before \"five\"")
                  ("five a hundred" . "\"a\" goes only first")
                  ("two point" . "nothing after \"point\"")
                  ("1.2.3" . "a second decimal point")
                  ("1.5 million" . "\"million\" after a decimal point")))
    (let ((err (should-error (earwig-parse-number (car case)) :type 'user-error)))
      (should (string-match-p (concat "\\`Can.t parse number \"" (regexp-quote (car case))
                                      "\": " (regexp-quote (cdr case)))
                              (error-message-string err)))))
  ;; WHOLE refuses decimals; NOERROR returns nil
  (should (equal (error-message-string
                  (should-error (earwig-parse-number "two point five" t) :type 'user-error))
                 "Not a whole number: \"two point five\""))
  (should (equal (earwig-parse-number "two" t) 2))
  (should-not (earwig-parse-number "lots" nil t))
  (should-not (earwig-parse-number "2.5" t t))
  ;; The match data stays, for the groups after the number
  (should (string-match "\\(.+\\) \\(words\\)" "twenty one words"))
  (earwig-parse-number "twenty one")
  (should (equal (match-string 2 "twenty one words") "words"))
  ;; Commands say why
  (with-temp-buffer
    (insert "a\nb\nc\n")
    (let (said)
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (setq said (apply #'format-message format args)))))
        (earwig-run-command "go to line two point five"))
      (should (string-search "Not a whole number" said)))
    (let ((inhibit-message t))
      (earwig-run-command "go to line two"))
    (should (= (line-number-at-pos) 2))))

(ert-deftest earwig-test-heard-words ()
  "A dash or dot written for silence is nothing heard."
  (should-not (earwig-heard-words-p "-"))
  (should-not (earwig-heard-words-p " — . "))
  (should (earwig-heard-words-p "Dash."))
  (should (earwig-heard-words-p "42")))

(ert-deftest earwig-test-wake-word ()
  (should (equal (earwig--strip-wake-word "Zelda, delete that") "delete that"))
  (should-not (earwig--strip-wake-word "delete that")))

;;;; Editing

(ert-deftest earwig-test-edit ()
  (should (equal (earwig-test-command "The quick brown fox jumps|" #'fundamental-mode
                                      "delete last two words")
                 "The quick brown"))
  (should (equal (earwig-test-command "I like emacs lisp a lot|" #'fundamental-mode
                                      "capitalize emacs lisp")
                 "I like Emacs Lisp a lot"))
  (should (equal (earwig-test-command "the lord of the rings|" #'fundamental-mode
                                      "title case this line")
                 "The Lord of the Rings")))

(ert-deftest earwig-test-replace ()
  (should (equal (earwig-test-command "Monday we meet. On monday too." #'fundamental-mode
                                      "replace monday with tuesday everywhere")
                 "Tuesday we meet. On tuesday too."))
  ;; The next, previous or every place the words are
  (should (equal (earwig-test-command "sharks a sharks| b sharks c sharks" #'text-mode
                                      "replace next sharks with dolphins")
                 "sharks a sharks b dolphins c sharks"))
  (should (equal (earwig-test-command "sharks a sharks| b sharks c sharks" #'text-mode
                                      "replace previous sharks with dolphins")
                 "dolphins a sharks b sharks c sharks"))
  (should (equal (earwig-test-command "sharks a| sharks" #'text-mode
                                      "replace every sharks with dolphins")
                 "dolphins a dolphins"))
  (should (equal (earwig-test-command "One sharks.\n\nTwo sharks| and sharks." #'text-mode
                                      "replace every sharks in this paragraph with dolphins")
                 "One sharks.\n\nTwo dolphins and dolphins.")))

(ert-deftest earwig-test-format ()
  (should (equal (earwig-test-command "Some important words|" #'org-mode
                                      "format bold last word")
                 "Some important *words*"))
  (should (equal (earwig-test-command "Some important *words*|" #'org-mode
                                      "format bold last word")
                 "Some important words"))
  ;; The style after the target
  (should (equal (earwig-test-command "Some important words|" #'org-mode
                                      "format last word bold")
                 "Some important *words*"))
  ;; WORDS in PART is every place they are there
  (should (equal (earwig-test-command "Moon one. Moon base two. The moon base three.|" #'org-mode
                                      "format italic moon base in the last three sentences")
                 "Moon one. /Moon base/ two. The /moon base/ three."))
  ;; A command that acts on one place takes the nearest
  (should (equal (earwig-test-region "Moon one. The moon base. Moon base two.|" #'org-mode
                                     "select moon base in the last three sentences")
                 "Moon base")))

(ert-deftest earwig-test-last-sentence ()
  "The sentence point ends, after its period, counts whole.
One point is inside doesn't, also just before its period: the last and
the next are the ones around it."
  (let ((sentence-end-double-space nil))
    (dolist (text '("One two. Three four.|" "One two. \"Three four.|\""))
      (should (equal (earwig-test-command text #'fundamental-mode "delete last sentence")
                     "One two.")))
    (should (equal (earwig-test-command "One two. Three four|." #'fundamental-mode
                                        "delete last sentence")
                   "Three four."))
    (should (equal (earwig-test-command "One two. Three four.| Five." #'fundamental-mode
                                        "delete last two sentences")
                   "Five."))
    (should (equal (earwig-test-command "One two. Three| four. Five six." #'fundamental-mode
                                        "delete last sentence")
                   "Three four. Five six."))
    (should (equal (earwig-test-command "One two. Three| four. Five six." #'fundamental-mode
                                        "delete next sentence")
                   "One two. Three four."))
    ;; As scopes
    (dolist (case '(("this sentence" . "A moon. A /moon/ costs more.")
                    ("previous sentence" . "A /moon/. A moon costs more.")
                    ("last sentence" . "A /moon/. A moon costs more.")))
      (should (equal (earwig-test-command "A moon. A moon costs| more." #'org-mode
                                          (concat "format italic moon in " (car case)))
                     (cdr case))))
    ;; Not past a planning line or a heading
    (let ((text "* TODO Laugh\nSCHEDULED: <2026-11-20 Fri>\nLoud, not too loud. It| should be menacing.\n* Next\nMore.\n"))
      (earwig-test-buffer text #'org-mode
        (let ((inhibit-message t))
          (earwig-run-command "select last sentence"))
        (should (equal (buffer-substring (region-beginning) (region-end)) "Loud, not too loud.")))
      (should (equal (earwig-test-command text #'org-mode "delete last two sentences")
                     "* TODO Laugh\nSCHEDULED: <2026-11-20 Fri>\nIt should be menacing.\n* Next\nMore.\n"))
      (should (equal (earwig-test-command text #'org-mode "delete next two sentences")
                     "* TODO Laugh\nSCHEDULED: <2026-11-20 Fri>\nLoud, not too loud. It should be menacing.\n* Next\nMore.\n")))
    ;; A period inside emphasis ends the sentence
    (should (equal (earwig-test-command "*It is tight.* Mercy| is extra." #'org-mode
                                        "delete last sentence")
                   "Mercy is extra."))))

(ert-deftest earwig-test-part-range ()
  "Parts of the buffer give their range, words to look for nil."
  (let ((sentence-end-double-space nil)
        (earwig--last-dictation nil)
        range)
    (earwig-test-buffer "One two. Three four. Five six.| Seven." #'fundamental-mode
      (setq range (earwig-part-range "Last two sentences")))
    (should (equal range '(10 . 31)))
    ;; Counts of more than one word, in parts, and decimals
    (earwig-test-buffer "a b c d e f g h i j k l m n o p q r s t u v w x y|" #'fundamental-mode
      (should (equal (earwig-part-range "last twenty one words") '(9 . 50)))
      (should (equal (earwig-part-range "last one one words") '(29 . 50)))
      (should (equal (error-message-string
                      (should-error (earwig-part-range "last two point five words")
                                    :type 'user-error))
                     "Not a whole number: \"two point five\""))
      (should-error (earwig-part-range "last few words") :type 'user-error))
    (earwig-test-buffer "One two. Three| four." #'fundamental-mode
      (setq range (list (earwig-part-range "the whole buffer")
                        (earwig-part-range "three four"))))
    (should (equal range '((1 . 21) nil)))
    (earwig-test-buffer "One two|" #'fundamental-mode
      (transient-mark-mode 1)
      (should-error (earwig-part-range nil) :type 'user-error)
      (set-mark 1)
      (activate-mark)
      (setq range (earwig-part-range "selection")))
    (should (equal range '(1 . 8)))))

(ert-deftest earwig-test-go-back ()
  "\"go back\" returns from the last go, whatever moved the mark since."
  (let ((inhibit-message t)
        (earwig--go-from nil))
    (earwig-test-buffer "One two| three" #'fundamental-mode
      (transient-mark-mode 1)
      (earwig-run-command "go after three")
      (should (= (point) 14))
      (earwig-run-command "select last word")
      (deactivate-mark)
      (earwig-run-command "go back")
      (should (= (point) 8))
      ;; And again, back to where it went
      (earwig-run-command "go back")
      (should (= (point) 14))
      ;; Not after "next one" that selects
      (earwig-run-command "go to top")
      (earwig-run-command "select one")
      (earwig-run-command "next one")
      (earwig-run-command "go back")
      (should (= (point) 14)))
    (with-temp-buffer
      (should-error (earwig-cmd-go-back) :type 'user-error))))

;;;; Targets and commands of phase 2

(defconst earwig-test-org "* Plans
SCHEDULED: <2026-11-24 Tue>
Some plans here.
** Budget review
Numbers are in.
*** Open questions
Who pays?
** Timeline
It is late|.
* Other
- milk
- eggs
  - brown
- bread
"
  "An Org buffer for the tests of headings, sections and items.")

(defun earwig-test-region (text mode command)
  "Return the region in TEXT in MODE after the voice COMMAND."
  (let (region)
    (earwig-test-buffer text mode
      (transient-mark-mode 1)
      (let ((inhibit-message t))
        (earwig-run-command command))
      (setq region (and (use-region-p) (buffer-substring (region-beginning) (region-end)))))
    region))

(ert-deftest earwig-test-heading-targets ()
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select this heading") "Timeline"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the previous heading")
                 "Open questions"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the next heading") "Other"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the parent heading") "Plans"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the parent headline") "Plans"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the previous section")
                 "** Budget review\nNumbers are in.\n*** Open questions\nWho pays?"))
  ;; The body is without the planning line and the subheadings
  (should (equal (earwig-test-region earwig-test-org #'org-mode
                                     "select the body of the heading with plans")
                 "Some plans here."))
  (should (equal (earwig-test-region earwig-test-org #'org-mode
                                     "select the subheadings of the heading with budget")
                 "*** Open questions\nWho pays?"))
  (should (equal (earwig-test-command earwig-test-org #'org-mode
                                      "delete everything under the heading with budget")
                 (replace-regexp-in-string "|" "" (string-replace "Numbers are in.
*** Open questions
Who pays?
" "" earwig-test-org))))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the item with eggs")
                 "- eggs\n  - brown"))
  ;; The words of "the heading with" must be in a title
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select the section with pays")
                 nil))
  ;; The first or last of a section count what's under its heading
  (should (equal (earwig-test-region earwig-test-org #'org-mode
                                     "select the last item of the section with other")
                 "- bread"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode
                                     "select the last heading of the section with plans")
                 "Timeline"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode
                                     "select the first section of the section with plans")
                 "** Budget review\nNumbers are in.\n*** Open questions\nWho pays?"))
  ;; "this", "that" or "a" heard for "the"
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select this section with budget")
                 "** Budget review\nNumbers are in.\n*** Open questions\nWho pays?"))
  (should (equal (earwig-test-region earwig-test-org #'org-mode "select a heading with budget")
                 "Budget review"))
  ;; "next heading" is a target, no longer a command of its own
  (should-not (earwig-find-command "next heading"))
  (should-not (earwig-find-command "next item")))

(ert-deftest earwig-test-word-targets ()
  (let ((sentence-end-double-space nil))
    (should (equal (earwig-test-command "a meow b meow c|" #'text-mode "uppercase every meow")
                   "a MEOW b MEOW c"))
    (should (equal (earwig-test-command "One meow. Two meow. Three meow.|" #'text-mode
                                        "uppercase every meow in the last two sentences")
                   "One meow. Two MEOW. Three MEOW."))
    (should (equal (earwig-test-command "one two three four two|" #'text-mode
                                        "capitalize each of one three and four")
                   "One two Three Four two"))
    ;; "A and B" is one target when it's there as words, two otherwise
    (should (equal (earwig-test-command "Salt and pepper. Salt. Pepper.|" #'text-mode
                                        "delete salt and pepper")
                   "Salt. Pepper."))
    (should (equal (earwig-test-command "We need salt. Also pepper.|" #'text-mode
                                        "delete salt and pepper")
                   "We need. Also."))
    (should (equal (earwig-test-command "Salt and pepper. Salt. Pepper.|" #'text-mode
                                        "delete both salt and pepper")
                   "Salt and pepper."))
    ;; The next and previous, from point
    (should (equal (earwig-test-buffer "two one |two three two" #'text-mode
                     (let ((inhibit-message t))
                       (earwig-run-command "go before the previous two")
                       (should (= (point) 1))
                       (earwig-run-command "go after the next two")
                       (should (= (point) 12))
                       (earwig-run-command "go to the end of this line")
                       (should (= (point) (point-max)))))
                   "two one two three two"))
    (should (equal (earwig-test-region "First one. The sentence with however here. Last.|"
                                       #'text-mode "select the sentence with however")
                   "The sentence with however here."))
    ;; The first or last of a part; "first" alone counts from the start of
    ;; this sentence, its natural container
    (should (equal (earwig-test-command "Who pays? Does the moat| need a lifeguard?" #'text-mode
                                        "delete the first word of this sentence")
                   "Who pays? The moat need a lifeguard?"))
    (should (equal (earwig-test-region "Who pays? Does the moat| need a lifeguard? Yes." #'text-mode
                                       "select the last two words of this sentence")
                   "a lifeguard"))
    (should (equal (earwig-test-command "Who pays? Does the moat| need a lifeguard?" #'text-mode
                                        "go to the beginning of this sentence delete first word")
                   "Who pays? The moat need a lifeguard?"))
    ;; The second, third ... of a part, from its start or its end
    (should (equal (earwig-test-region "One a. Two b. Three c. Four d.|" #'text-mode
                                       "select the second sentence of this paragraph")
                   "Two b."))
    (should (equal (earwig-test-region "One a. Two b. Three c. Four d.|" #'text-mode
                                       "select the third to last sentence in this paragraph")
                   "Two b."))
    (should (equal (earwig-test-region "One a. Two b. Three c. Four d.|" #'text-mode
                                       "select the next to last word of this paragraph")
                   "Four"))
    (should (equal (earwig-test-region "- a\n- b\n- c|\n" #'org-mode
                                       "select the 2nd item of the whole buffer")
                   "- b"))
    ;; "the word" for words that mean something else in a target
    (should (equal (earwig-find-command "wrap the word this in single quotes")
                   `(earwig-say-wrap ,(earwig-test-target '(words "this")) single-quotes)))))

(ert-deftest earwig-test-delete-tidies ()
  "Deleting the start of a sentence takes punctuation left there, passing on a capital."
  (let ((sentence-end-double-space nil))
    (should (equal (earwig-test-command "- Yeah! Igor owns the lightning|" #'org-mode "delete yeah")
                   "- Igor owns the lightning"))
    (should (equal (earwig-test-command "Done. So, the plan works.|" #'text-mode "delete so")
                   "Done. The plan works."))
    (should (equal (earwig-test-command "f(a, b)|" #'text-mode "delete a")
                   "f(b)"))
    ;; Not in the middle of a sentence
    (should (equal (earwig-test-command "It works now.|" #'text-mode "delete now")
                   "It works."))
    ;; Nor when dictation takes its place
    (should (equal (earwig-test-command "Yeah! Igor owns it.|" #'text-mode "rewrite yeah")
                   "! Igor owns it."))))

(ert-deftest earwig-test-delete-tidies-leftovers ()
  "Deleting takes punctuation left doubled, and markup or brackets left around nothing."
  (let ((sentence-end-double-space nil))
    (dolist (case '(("Not too loud, because they cried.|" "cut because through cried"
                     "Not too loud.")
                    ("Loud, really loud, but quiet.|" "delete really loud"
                     "Loud, but quiet.")
                    ("Values: speed, rigor.|" "delete speed" "Values: rigor.")
                    ("Tea, milk; sugar.|" "delete milk" "Tea; sugar.")
                    ("Lasers (red, green) here.|" "delete green" "Lasers (red) here.")
                    ("A (\"premium feature\") ok.|" "delete premium feature" "A ok.")))
      (should (equal (earwig-test-command (car case) #'text-mode (cadr case))
                     (caddr case))))
    (should (equal (earwig-test-command "We agreed to _unveil it on Monday_. Yes.|" #'org-mode
                                        "cut from unveil through Monday")
                   "We agreed to. Yes."))
    (when (require 'markdown-mode nil t)
      (should (equal (earwig-test-command "We agreed to **unveil it** today.|" #'markdown-mode
                                          "delete unveil it")
                     "We agreed to today.")))
    ;; Markers inside words aren't markup
    (should (equal (earwig-test-command "Use a_b_c and more.|" #'org-mode "delete and more")
                   "Use a_b_c."))))

(ert-deftest earwig-test-move ()
  (let ((sentence-end-double-space nil)
        (earwig-flash nil))
    ;; A section takes the level of where it goes
    (should (equal (earwig-test-command "* A\n** B|\n* C\n" #'org-mode
                                        "move this section after the section with c")
                   "* A\n* C\n* B\n"))
    (should (equal (earwig-test-command "* A\n** B|\nb\n* C\n" #'org-mode
                                        "move this section under the heading with c")
                   "* A\n* C\n** B\nb\n"))
    (should (equal (earwig-test-command earwig-test-org #'org-mode
                                        "move this section before the section with budget")
                   "* Plans
SCHEDULED: <2026-11-24 Tue>
Some plans here.
** Timeline
It is late.
** Budget review
Numbers are in.
*** Open questions
Who pays?
* Other
- milk
- eggs
  - brown
- bread
"))
    ;; Items as lines, indented where they go
    (should (equal (earwig-test-command "- milk\n- eggs\n  - brown\n- bread|\n" #'org-mode
                                        "move the item with milk after the item with bread")
                   "- eggs\n  - brown\n- bread\n- milk\n"))
    (should (equal (earwig-test-command "- milk\n- eggs\n- bread|\n" #'org-mode
                                        "move the item with bread under the item with milk")
                   "- milk\n  - bread\n- eggs\n"))
    ;; Paragraphs as paragraphs, other text spaced as dictation is
    (should (equal (earwig-test-command "First.\n\nSecond here.\n\nThird|." #'text-mode
                                        "move this paragraph before the paragraph with second")
                   "First.\n\nThird.\n\nSecond here."))
    (should (equal (earwig-test-command "one two three four|" #'text-mode "move two after four")
                   "one three four two"))
    (should (equal (earwig-test-command "one two three four|" #'text-mode
                                        "copy two to the start of this line")
                   "two one two three four"))
    ;; Into an empty body, on a line of its own
    (should (equal (earwig-test-command "* A\nSome text.\n* B\n* C|\n" #'org-mode
                                        "copy some text to the end of the body of the heading with b")
                   "* A\nSome text.\n* B\nSome text\n* C\n"))
    ;; "that" is what went in last
    (should (equal (earwig-test-command "- call mum\n- buy milk|\n" #'org-mode
                                        "duplicate the item with call mum and then replace mum with dad in that")
                   "- call mum\n- call dad\n- buy milk\n"))
    (should (equal (earwig-test-command "one two three four|" #'text-mode
                                        "swap two with four uppercase that")
                   "one four three TWO"))
    (should (equal (earwig-test-command "* A\n** B\nb\n** C\nc|\n" #'org-mode
                                        "swap this section with the section with b")
                   "* A\n** C\nc\n** B\nb\n"))
    ;; One undo step
    (should (equal (earwig-test-buffer "one two three four|" #'text-mode
                     (buffer-enable-undo)
                     (let ((inhibit-message t))
                       (earwig-run-command "move two after four"))
                     (undo-boundary)
                     (undo))
                   "one two three four"))))

(ert-deftest earwig-test-markdown-sections ()
  "Markdown's # headings, not those in code blocks, and blank lines between sections."
  (skip-unless (require 'markdown-mode nil t))
  (let ((earwig-flash nil)
        (text "# Plans\n\n## Budget\n\nNumbers.\n\n```sh\n# not a heading\n```\n\n## Timeline\n\nLate|.\n"))
    (should (equal (earwig-test-command text #'markdown-mode
                                        "move this section before the section with budget")
                   "# Plans\n\n## Timeline\n\nLate.\n\n## Budget\n\nNumbers.\n\n```sh\n# not a heading\n```\n"))
    (should (equal (earwig-test-region text #'markdown-mode "select the previous heading")
                   "Budget"))))

(ert-deftest earwig-test-rewrite ()
  (should (equal (earwig-test-buffer "A big dog|" #'text-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "rewrite big"))
                   (should (= (point) 3)))
                 "A dog"))
  ;; A list item keeps its bullet
  (should (equal (earwig-test-command "- milk\n- eggs|\n" #'org-mode "rewrite this item")
                 "- milk\n- \n"))
  ;; A heading keeps its stars and space, and the dictation is its title
  (should (equal (earwig-test-buffer "* Notes\n* Old title|\n" #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "rewrite this heading"))
                   (earwig-insert-dictation (list "lessons learned.") (current-buffer) (point)))
                 "* Notes\n* Lessons learned\n")))

(defun earwig-test-rewrite-dictate (text command dictation)
  "Return TEXT after the voice COMMAND and then DICTATION where it leaves point."
  (let ((inhibit-message t)
        (earwig-flash nil)
        (sentence-end-double-space nil))
    (earwig-test-buffer text #'text-mode
      (earwig-run-command command)
      (insert (earwig--process-text dictation (current-buffer) (point))))))

(ert-deftest earwig-test-rewrite-sentence-end ()
  "\"rewrite\" deletes what \"delete\" does, the period that ends it too."
  (let ((text "And this is the other one behind it. This second sentence here.|"))
    ;; "that sentence" is the one with "other", not the one at the cursor
    (should (equal (earwig-test-rewrite-dictate
                    text "rewrite from other through the end of that sentence" "first thing period")
                   "And this is the first thing. This second sentence here."))
    (should (equal (earwig-test-rewrite-dictate
                    text "rewrite from other through the end of that sentence"
                    "first thing question mark")
                   "And this is the first thing? This second sentence here."))
    ;; As "delete"
    (should (equal (let ((sentence-end-double-space nil))
                     (earwig-test-command text #'text-mode
                                          "delete from other through the end of that sentence"))
                   "And this is the This second sentence here.")))
  ;; The rest of a sentence goes with its period, as "rewrite from" does
  (should (equal (earwig-test-rewrite-dictate "Alex would |rather rent a boat. Maybe we can do both."
                                              "rewrite the rest of the sentence"
                                              "prefer a canoe period")
                 "Alex would prefer a canoe. Maybe we can do both."))
  (should (equal (earwig-test-rewrite-dictate "This is a first sentence.| This is a second sentence."
                                              "rewrite from first" "great idea period")
                 "This is a great idea. This is a second sentence."))
  ;; A target that stops short of the period leaves it
  (should (equal (earwig-test-rewrite-dictate "Alex would |rather rent a boat. Maybe we can do both."
                                              "rewrite until boat" "Prefer a canoe.")
                 "Alex would prefer a canoe. Maybe we can do both."))
  ;; A whole sentence goes with its period, to be dictated with one
  (should (equal (earwig-test-rewrite-dictate "First one. Second |one here. Third."
                                              "rewrite this sentence" "Replaced.")
                 "First one. Replaced. Third."))
  (should (equal (earwig-test-rewrite-dictate "First one. |Second one here. Third."
                                              "rewrite the rest of the sentence" "Replaced.")
                 "First one. Replaced. Third.")))

(ert-deftest earwig-test-rewrite-back-to ()
  "\"rewrite back to\" deletes as backspace would, and dictation starts."
  (let ((earwig-flash nil)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-buffer "This is a simple sentence.| There's more." #'text-mode
                     (let ((inhibit-message t)
                           (earwig--dictate-after-command nil))
                       (earwig-run-command "rewrite back to simple")
                       (should earwig--dictate-after-command))
                     (insert "|"))
                   "This is a | There's more."))
    (should (equal (earwig-test-command "This is a simple sentence. |There's more." #'text-mode
                                        "rewrite back to simple")
                   "This is a There's more."))
    (should (equal (earwig-test-command "This is a simple sentence. |There's more." #'text-mode
                                        "rewrite back to the end of this is a")
                   "This is aThere's more."))
    ;; In a word, only what's before the cursor
    (should (equal (earwig-test-command "This is a simple sen|tence." #'text-mode
                                        "rewrite back to simple")
                   "This is a tence."))
    (should (equal (earwig-test-rewrite-dictate "This is a simple sentence.| There's more."
                                                "rewrite back to simple" "great idea period")
                   "This is a great idea. There's more."))
    ;; Not "back to": the period stays, and dictation starts
    (let ((earwig--dictate-after-command nil))
      (earwig-test-command "One. Two three.|" #'text-mode "rewrite last word")
      (should earwig--dictate-after-command))))

(ert-deftest earwig-test-from-back ()
  "\"from X\" alone is \"back to X\"; with \"to\" after it, a span."
  (let ((earwig-flash nil)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-command "This is a simple sentence.| There's more." #'text-mode
                                        "rewrite from simple")
                   "This is a  There's more."))
    (should (equal (earwig-test-command "This is a simple sentence. |There's more." #'text-mode
                                        "rewrite from simple")
                   "This is a There's more."))
    ;; The nearest before the cursor
    (should (equal (earwig-test-command "Simple one. This is a simple sentence. |More." #'text-mode
                                        "delete from simple")
                   "Simple one. This is a More."))
    (should (equal (earwig-test-command "This is a simple sentence. |More." #'text-mode
                                        "rewrite from the end of simple")
                   "This is a simpleMore."))
    ;; Over the words "from simple" in the buffer; "the words" finds those
    (should (equal (earwig-test-command "One from simple here. Two simple.|" #'text-mode
                                        "rewrite from simple")
                   "One from simple here. Two "))
    (should (equal (earwig-test-command "One from simple here. Two simple.|" #'text-mode
                                        "rewrite the words from simple")
                   "One here. Two simple."))
    ;; "to" after it makes a span: this copies from simple to the end of
    ;; the paragraph, not the text from simple to the cursor to its end
    (should (equal (earwig-test-buffer "Alpha simple beta.\n\nGamma |delta.\n" #'text-mode
                     (let ((inhibit-message t)
                           (kill-ring nil))
                       (earwig-run-command "copy from simple to the end of the paragraph")
                       (should (equal (current-kill 0) "simple beta."))))
                   "Alpha simple beta.\n\nGamma delta.\n"))
    (should-not (earwig--from-back-clash-p '(earwig-target-from-back) '("from" "simple")))
    (should (earwig--from-back-clash-p '(earwig-target-from-back)
                                       '("move" "from" "simple" "to" "the" "end")))
    (should-not (earwig--from-back-clash-p '(earwig-target-span-from)
                                           '("move" "from" "simple" "to" "the" "end")))))

(ert-deftest earwig-test-from-here ()
  "\"here\", \"back to\", \"until\" and \"the rest of\" go from the cursor."
  (let ((earwig-flash nil)
        (sentence-end-double-space nil)
        (text "Once in a while a sentence will be in the middle of |paragraphs that don't mean anything."))
    (should (equal (earwig-test-buffer text #'text-mode
                     (let ((inhibit-message t))
                       (earwig-run-command "rewrite back to middle"))
                     (should (looking-at-p "paragraphs")))
                   "Once in a while a sentence will be in the paragraphs that don't mean anything."))
    (should (equal (earwig-test-command text #'text-mode "delete until mean")
                   "Once in a while a sentence will be in the middle of anything."))
    (should (equal (earwig-test-command text #'text-mode "delete up to the end of the sentence")
                   "Once in a while a sentence will be in the middle of"))
    ;; "to", "till" and "til" as "until"
    (should (equal (earwig-test-command text #'text-mode "delete to the end of the sentence")
                   "Once in a while a sentence will be in the middle of"))
    (should (equal (earwig-test-command text #'text-mode "delete to end of sentence")
                   "Once in a while a sentence will be in the middle of"))
    (should (equal (earwig-test-command text #'text-mode "delete till mean")
                   "Once in a while a sentence will be in the middle of anything."))
    (should (equal (earwig-test-command text #'text-mode "delete til the word mean")
                   "Once in a while a sentence will be in the middle of anything."))
    (should (equal (earwig-test-command text #'text-mode "delete to the word mean")
                   "Once in a while a sentence will be in the middle of anything."))
    (should (equal (earwig-test-command text #'text-mode "delete while till middle")
                   "Once in a of paragraphs that don't mean anything."))
    ;; "to" before words alone is words: many phrases start with it
    (should (equal (earwig-test-command "Things |to do today." #'text-mode "delete to do")
                   "Things today."))
    (should (equal (earwig-test-command text #'text-mode "delete rest of sentence")
                   "Once in a while a sentence will be in the middle of"))
    (should (equal (earwig-test-command text #'text-mode "delete back to the start of the sentence")
                   "Paragraphs that don't mean anything."))
    (should (equal (earwig-test-command text #'text-mode "delete from here to while")
                   "Once in a paragraphs that don't mean anything."))
    (should (equal (earwig-test-command text #'text-mode "delete from sentence will to the cursor")
                   "Once in a while a paragraphs that don't mean anything."))
    ;; In a word, here is all of it
    (should (equal (earwig-test-command
                    "Once in a while a sentence will be in the middle of para|graphs that don't mean anything."
                    #'text-mode "delete back to middle")
                   "Once in a while a sentence will be in the that don't mean anything."))
    ;; "back to" looks before the cursor, "until" after it
    (should (equal (earwig-test-command "middle a middle b |c middle d" #'text-mode
                                        "delete back to middle")
                   "middle a c middle d"))
    (should (equal (earwig-test-command "middle a middle b |c middle d" #'text-mode
                                        "delete until middle")
                   "middle a middle b d"))
    (should (equal (earwig-test-command "One two |three four\nfive" #'text-mode
                                        "delete the rest of the line")
                   "One two\nfive"))
    (should (equal (earwig-test-command "- one two |three four\n- five\n" #'org-mode
                                        "delete rest of this item")
                   "- one two\n- five\n"))
    ;; At the end already, there's nothing to delete
    (should-error (earwig-test-buffer "Done.|" #'text-mode
                    (earwig-cmd-edit 'delete (car (earwig--parse-rule 'earwig-target
                                                                      "the rest of the sentence"))))
                  :type 'user-error)))

(defconst earwig-test-go-to-org "* Plans
Intro with budget.
- ap|ple
- banana
  - banana split
- cherry
See [[https://a.example][first]] and [[https://b.example][second]].
** Budget review
Body.
* Notes
Last.
"
  "An Org buffer for \"go to\" and \"next one\"; point is at |.")

(ert-deftest earwig-test-go-to ()
  "\"go to PART\" goes to its start, and \"next one\" steps on from it."
  (let ((inhibit-message t)
        (earwig-flash nil))
    (earwig-test-buffer earwig-test-go-to-org #'org-mode
      (let ((start (point)))
        (earwig-run-command "go to the next heading")
        (should (looking-at-p "Budget review"))
        (earwig-run-command "next one")
        (should (looking-at-p "Notes$"))
        (earwig-run-command "previous one")
        (should (looking-at-p "Budget review"))
        (earwig-run-command "go back")
        (should (looking-at-p "Notes$"))
        (goto-char start)
        (earwig-run-command "go to the heading with budget")
        (should (looking-at-p "Budget review"))
        (goto-char start)
        (earwig-run-command "go to the last item of this list")
        (should (looking-at-p "- cherry"))
        (earwig-run-command "previous one")
        (should (looking-at-p "  - banana split"))
        (goto-char start)
        (earwig-run-command "go to next link")
        (should (looking-at-p "\\[\\[https://a"))
        (earwig-run-command "next one")
        (should (looking-at-p "\\[\\[https://b"))
        ;; The end of a unit, and on to the end of the next
        (goto-char start)
        (earwig-run-command "go to the end of the next heading")
        (should (looking-back "Budget review" (line-beginning-position)))
        (earwig-run-command "next one")
        (should (looking-back "Notes" (line-beginning-position)))
        ;; "go before" and "select" step by unit too
        (goto-char start)
        (earwig-run-command "go before the next item")
        (should (looking-at-p "- banana$"))
        (earwig-run-command "next one")
        (should (looking-at-p "  - banana split"))
        (goto-char start)
        (transient-mark-mode 1)
        (earwig-run-command "select the next heading")
        (earwig-run-command "next one")
        (should (equal (buffer-substring (region-beginning) (region-end)) "Notes"))
        (deactivate-mark)
        ;; "go to line" waits for its number, and "go to heading" picks one
        (goto-char start)
        (earwig-run-command "go to line")
        (should (= (point) start))
        (should-not (earwig-commands-complete-p "go to line"))
        (should (eq (car (earwig-find-command "go to heading")) 'earwig-say-goto-heading))
        (should (eq (car (earwig-find-command "go to heading budget")) 'earwig-say-goto-heading))
        (earwig-run-command "go to the line")
        (should (bolp))
        ;; Not to words alone
        (should-not (earwig-find-command "go to budget"))))))

(ert-deftest earwig-test-this-list ()
  "\"this list\" is the list point is in, at the level of its item."
  (let ((inhibit-message t)
        (earwig-flash nil))
    (should (equal (earwig-test-command "Fruit:\n- apple\n- ban|ana\n  - split\n- cherry\n\nAfter.\n"
                                        #'org-mode "delete the first item of this list")
                   "Fruit:\n- banana\n  - split\n- cherry\n\nAfter.\n"))
    (should (equal (earwig-test-command "- apple\n- banana\n  - sp|lit\n  - sundae\n- cherry\n"
                                        #'org-mode "delete the last item of the list")
                   "- apple\n- banana\n  - split\n- cherry\n"))
    (should-error (earwig-test-buffer "No |list here." #'text-mode
                    (earwig-cmd-edit 'delete (car (earwig--parse-rule 'earwig-target "this list"))))
                  :type 'user-error)))

(ert-deftest earwig-test-deselect ()
  "\"deselect\", \"unselect\" and \"clear selection\" deactivate the region."
  (let ((inhibit-message t))
    (earwig-test-buffer "One two three|" #'text-mode
      (transient-mark-mode 1)
      (dolist (said '("deselect" "unselect" "clear selection" "clear the selection"))
        (earwig-run-command "select last word")
        (should (region-active-p))
        (earwig-run-command said)
        (should-not (region-active-p))
        (should (= (point) 14)))
      ;; Nothing selected, nothing to do, and the chain goes on
      (earwig-run-command "deselect and then go to top")
      (should (bobp)))))

(ert-deftest earwig-test-revert ()
  "\"revert buffer\" and \"reload\" revert, Emacs asking first with unsaved changes."
  (let ((inhibit-message t)
        (file (make-temp-file "earwig-test-revert" nil ".txt" "On disk.\n"))
        asked answer)
    (unwind-protect
        (with-current-buffer (find-file-noselect file)
          (unwind-protect
              (cl-letf (((symbol-function 'yes-or-no-p)
                         (lambda (prompt) (setq asked prompt) answer)))
                ;; Changed on disk, unmodified here: no asking
                (with-temp-file file (insert "Changed on disk.\n"))
                (earwig-run-command "reload")
                (should (equal (buffer-string) "Changed on disk.\n"))
                (should-not asked)
                ;; Unsaved changes: Emacs asks
                (goto-char (point-max))
                (insert "Unsaved.\n")
                (setq answer nil)
                (earwig-run-command "revert buffer")
                (should (string-prefix-p "Discard edits" asked))
                (should (equal (buffer-string) "Changed on disk.\nUnsaved.\n"))
                (setq answer t asked nil)
                (earwig-run-command "revert the file")
                (should asked)
                (should (equal (buffer-string) "Changed on disk.\n"))
                (should-not (buffer-modified-p)))
            (set-buffer-modified-p nil)
            (kill-buffer)))
      (delete-file file))))

(defconst earwig-test-checkboxes "* Tasks [0/3]
- [ ] parent [0/2]
  - [ ] a
  - [ ] b
- [X] done
- [ ] buy milk
- plain
"
  "An Org buffer with checkboxes.")

(ert-deftest earwig-test-checkboxes ()
  "\"check\", \"uncheck\" and \"toggle\" the checkboxes of a target."
  (let ((inhibit-message t)
        (earwig-flash nil))
    ;; Words: the item they're in
    (should (string-match-p "^- \\[X\\] buy milk$"
                            (earwig-test-command earwig-test-checkboxes #'org-mode "check milk")))
    (should (string-match-p "^- \\[X\\] buy milk$"
                            (earwig-test-command earwig-test-checkboxes #'org-mode
                                                 "check off the item with milk")))
    (should (string-match-p "^- \\[ \\] done$"
                            (earwig-test-command earwig-test-checkboxes #'org-mode
                                                 "uncheck the checkbox with done")))
    ;; An item takes its sub-items with it, and Org updates the cookies
    (should (equal (earwig-test-command earwig-test-checkboxes #'org-mode
                                        "check the item with parent")
                   "* Tasks [2/3]
- [X] parent [2/2]
  - [X] a
  - [X] b
- [X] done
- [ ] buy milk
- plain
"))
    ;; A sub-item alone: Org marks its parent partly done
    (should (string-match-p "^- \\[-\\] parent \\[1/2\\]$"
                            (earwig-test-command earwig-test-checkboxes #'org-mode "check a")))
    ;; Toggle: as the first is not
    (should (string-match-p "^- \\[ \\] done$"
                            (earwig-test-command earwig-test-checkboxes #'org-mode "toggle done")))
    (should (equal (earwig-test-command earwig-test-checkboxes #'org-mode "toggle this section")
                   "* Tasks [3/3]
- [X] parent [2/2]
  - [X] a
  - [X] b
- [X] done
- [X] buy milk
- plain
"))
    (should (string-match-p "\\`\\* Tasks \\[0/3\\]\n- \\[ \\] parent"
                            (earwig-test-command earwig-test-checkboxes #'org-mode
                                                 "uncheck every checkbox")))
    ;; The item at point, without a target
    (should (string-match-p "^- \\[X\\] buy milk$"
                            (earwig-test-command (string-replace "buy milk" "buy| milk"
                                                                 earwig-test-checkboxes)
                                                 #'org-mode "check")))
    ;; No checkbox there
    (should (equal (earwig-test-command earwig-test-checkboxes #'org-mode "check plain")
                   earwig-test-checkboxes))
    ;; Markdown, and the [-] of Org's partly done; "every" toggles each
    (should (equal (earwig-test-command "- [ ] one\n- [x] two\n- [-] three\n" #'text-mode
                                        "toggle every checkbox")
                   "- [x] one\n- [ ] two\n- [x] three\n"))
    (should (equal (earwig-test-command "- [ ] one\n- [x] two\n" #'text-mode "uncheck two")
                   "- [ ] one\n- [ ] two\n"))
    ;; "check 2" and "check all" are a list's to choose from, while one's open
    (earwig-test-buffer "- [ ] one\n- [ ] two\n" #'text-mode
      (let ((buffer (current-buffer)))
        (earwig-choose "Pick" '("a" "b") #'ignore :multiple t)
        (unwind-protect
            (progn
              (earwig-run-command "check all")
              (should (equal (length (earwig--choice-marked earwig--choice)) 2)))
          (earwig-choose-close t))
        (should (equal (with-current-buffer buffer (buffer-string))
                       "- [ ] one\n- [ ] two\n"))
        (set-buffer buffer)))))

(ert-deftest earwig-test-continue-at-without-the ()
  (should (equal (earwig-find-command "continue at end") '(earwig-say-continue-at "end")))
  (should (equal (earwig-find-command "continue at the top") '(earwig-say-continue-at "top"))))

(ert-deftest earwig-test-next-paragraph-from-inside ()
  "The paragraph point is inside isn't the next or the last one."
  (let ((text "One a. One b.\n\nTwo a|. Two b.\n\nThree a. Three b.\n")
        (sentence-end-double-space nil)
        (transient-mark-mode t)
        (inhibit-message t))
    (dolist (mode '(text-mode org-mode))
      (pcase-dolist (`(,command . ,expected)
                     '(("select next paragraph" . "Three a. Three b.")
                       ("select previous paragraph" . "One a. One b.")
                       ("select last paragraph" . "One a. One b.")))
        (ert-info ((format "%s in %s" command mode))
          (earwig-test-buffer text mode
            (earwig-run-command command)
            (should (equal (buffer-substring (region-beginning) (region-end)) expected))))))
    ;; At its end, it's still the last one, and the next is the one after
    (dolist (command '("select last paragraph" "select this paragraph"))
      (earwig-test-buffer "One a.\n\nTwo a. Two b.|\n\nThree a.\n" #'text-mode
        (earwig-run-command command)
        (should (equal (buffer-substring (region-beginning) (region-end)) "Two a. Two b."))))
    (earwig-test-buffer "One a.\n\nTwo a. Two b.|\n\nThree a.\n" #'text-mode
      (earwig-run-command "select next paragraph")
      (should (equal (buffer-substring (region-beginning) (region-end)) "Three a.")))))

(ert-deftest earwig-test-span-from-first ()
  "The end of a span is looked for from its start."
  (let ((earwig-flash nil)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-command "One two. Three four. Five six.|" #'text-mode
                                        "delete from two through the next sentence")
                   "One Five six."))
    (should (equal (earwig-test-command "Alpha beta.\n\nGamma |delta." #'text-mode
                                        "delete from beta through the end of this paragraph")
                   "Alpha\n\nGamma delta."))
    ;; "here" is still the cursor
    (should (equal (earwig-test-command "Alpha beta gamma |delta." #'text-mode
                                        "delete from beta to here")
                   "Alpha delta."))))

(ert-deftest earwig-test-wrap ()
  (let ((earwig-flash nil))
    (should (equal (earwig-test-command "The budget is final.|" #'text-mode
                                        "wrap budget in quotes")
                   "The \"budget\" is final."))
    (should (equal (earwig-test-command "He said “hi”. The budget|" #'text-mode
                                        "put quotes around budget")
                   "He said “hi”. The “budget”"))
    (should (equal (earwig-test-command "Some words here and there|" #'text-mode
                                        "wrap words here in dashes")
                   "Some — words here — and there"))
    (should (equal (earwig-test-command "Some which words context here|" #'text-mode
                                        "wrap from which until context into parenthesis")
                   "Some (which words context) here"))
    (should (equal (earwig-test-command "A dog the big one barks.|" #'text-mode
                                        "wrap the big one in commas")
                   "A dog, the big one, barks."))
    ;; A quote or bracket it has one of goes in with it
    (should (equal (earwig-test-command "The small one has a \"fireplace\"|" #'text-mode
                                        "wrap last two words in parentheses")
                   "The small one has (a \"fireplace\")"))
    (should (equal (earwig-test-command "It has a “fireplace.” Nice.|" #'text-mode
                                        "wrap a fireplace in parentheses")
                   "It has (a “fireplace.”) Nice."))
    (should (equal (earwig-test-command "He said \"go now\" loudly.|" #'text-mode
                                        "wrap from go through loudly in parentheses")
                   "He said (\"go now\" loudly)."))
    (should (equal (earwig-test-command "f(a, (b c), d)|" #'text-mode "unwrap b")
                   "f(a, b c, d)"))
    (should (equal (earwig-test-command "Say 'go' but don't.|" #'text-mode "unwrap go")
                   "Say go but don't."))
    (should (equal (earwig-test-command "A dog, the big one, barks.|" #'text-mode
                                        "replace the commas around the big one with dashes")
                   "A dog — the big one — barks."))
    (should (equal (earwig-test-command "It is (as noted) final.|" #'text-mode
                                        "change the parentheses around as noted to commas")
                   "It is, as noted, final."))
    (should (equal (earwig-test-command "An aside at the end, like this.|" #'text-mode
                                        "remove the commas around like this")
                   "An aside at the end like this."))))

(ert-deftest earwig-test-move-to ()
  "\"to\" or \"into\" a target is \"under\" it, and a selection of whole items moves as items."
  (let ((earwig-flash nil)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-buffer "* A\n1. one\n2. two\n3. three\n* B\nText.|\n" #'org-mode
                     (transient-mark-mode 1)
                     (let ((inhibit-message t))
                       (earwig-run-command "select the first two items of the section with a")
                       (earwig-run-command "move that to the section with b")))
                   "* A\n1. three\n* B\nText.\n1. one\n2. two\n"))
    (should (equal (earwig-test-command "* A\n- one\n* B|\n" #'org-mode
                                        "move the item with one into the heading with b")
                   "* A\n* B\n- one\n"))
    ;; "to the end of" is still the end of
    (should (equal (earwig-test-command "One. Two.|" #'text-mode
                                        "move the first sentence of this paragraph to the end of this paragraph")
                   "Two. One."))
    ;; "the" is optional
    (should (equal (earwig-test-command "One two. |Three four. Five six.\n\nSeven." #'text-mode
                                        "move this sentence to end of paragraph")
                   "One two. Five six. Three four.\n\nSeven."))
    (should (equal (earwig-test-command "|One. Two. Three. Four.\n\nFive." #'text-mode
                                        "move next two sentences to end of paragraph")
                   "Three. Four. One. Two.\n\nFive."))
    (should (equal (earwig-test-command "One two. |Three four. Five six." #'text-mode
                                        "move this sentence to beginning of paragraph")
                   "Three four. One two. Five six."))))

(ert-deftest earwig-test-checkbox-targets ()
  "\"checkbox\" is an item with one; items and checkboxes move under each other."
  (let ((earwig-flash nil)
        (list "* T\n- [ ] Find a cat\n- Feed the cat\n- [ ] Pet the cat|\n"))
    (should (equal (earwig-test-command list #'org-mode
                                        "move the checkbox with pet the cat under the item with feed the cat")
                   "* T\n- [ ] Find a cat\n- Feed the cat\n  - [ ] Pet the cat\n"))
    (should (equal (earwig-test-command list #'org-mode
                                        "move the item with feed the cat under the checkbox with find a cat")
                   "* T\n- [ ] Find a cat\n  - Feed the cat\n- [ ] Pet the cat\n"))
    (should (equal (earwig-test-region list #'org-mode "select the previous checkbox")
                   "- [ ] Find a cat"))
    ;; An item without one isn't a checkbox
    (should-not (earwig-test-region list #'org-mode "select the checkbox with feed"))
    ;; Deleting a sub-item leaves the next one's indentation alone
    (should (equal (earwig-test-command "- [ ] a\n  - [ ] feed\n  - [ ] pet|\n" #'org-mode
                                        "delete the checkbox with feed")
                   "- [ ] a\n  - [ ] pet\n"))
    ;; A sub-item put under a heading goes to the margin, its own sub-items with it
    (should (equal (earwig-test-command "* A\n- a\n  - feed\n    - more\n* B|\n" #'org-mode
                                        "copy the item with feed to the heading with b")
                   "* A\n- a\n  - feed\n    - more\n* B\n- feed\n  - more\n"))))

(ert-deftest earwig-test-new-sub-checkbox ()
  "A checkbox or item one level deeper, by its phrase in dictation or under a target."
  (dolist (case '(("new item under this item" . "- [ ] a\n  - \n")
                  ("new checkbox under this item" . "- [ ] a\n  - [ ] \n")
                  ("new sub checkbox" . "- [ ] a\n  - [ ] \n")
                  ("new checkbox after this item" . "- [ ] a\n- [ ] \n")))
    (should (equal (earwig-test-command "- [ ] a|\n" #'org-mode (car case)) (cdr case)))))

(ert-deftest earwig-test-new-item-no-checkbox ()
  "Only \"new checkbox\" makes a checkbox, even in a list of them."
  (dolist (mode '(org-mode markdown-mode))
    (when (fboundp mode)
      (should (equal (earwig-test-buffer "- [ ] one|\n" mode
                       (earwig-structure-do 'item))
                     "- [ ] one\n- \n"))
      (should (equal (earwig-test-buffer "- [ ] one|\n" mode
                       (earwig-structure-do 'checkbox))
                     "- [ ] one\n- [ ] \n"))))
  (should (equal (earwig-test-command "* A\n- [ ] one\n* B|\n" #'org-mode
                                      "new item under the heading with a")
                 "* A\n- [ ] one\n- \n* B\n"))
  (should (equal (earwig-test-command "- [ ] one\n- [ ] two|\n" #'org-mode
                                      "new item before the item with two")
                 "- [ ] one\n- \n- [ ] two\n")))

(ert-deftest earwig-test-new-item-under-heading ()
  ;; The list the heading's text ends with goes on, at its outer level
  (should (equal (earwig-test-command "* A\nText.\n- one\n  - sub\n- two\n* B|\n" #'org-mode
                                      "new item under the heading with a")
                 "* A\nText.\n- one\n  - sub\n- two\n- \n* B\n"))
  (should (equal (earwig-test-command "* A\n1. one\n2. two\n* B|\n" #'org-mode
                                      "new item under heading with a")
                 "* A\n1. one\n2. two\n3. \n* B\n"))
  ;; Else a list starts, after the text or in an empty body
  (should (equal (earwig-test-command "* A\nText.\n* B|\n" #'org-mode
                                      "new item under the heading with a")
                 "* A\nText.\n\n- \n* B\n"))
  (should (equal (earwig-test-command "* A\n* B|\n" #'org-mode
                                      "new item under the heading with a")
                 "* A\n- \n* B\n"))
  ;; Dictation fills it
  (should (equal (earwig-test-buffer "* Lessons\n* B|\n" #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "new item under the heading with lessons"))
                   (earwig-insert-dictation (list "denied.") (current-buffer) (point)))
                 "* Lessons\n- Denied\n* B\n")))

(ert-deftest earwig-test-new-at ()
  (should (equal (earwig-test-command earwig-test-org #'org-mode
                                      "new heading after the heading with budget")
                 (string-replace "** Timeline" "** \n** Timeline"
                                 (string-replace "|" "" earwig-test-org))))
  (should (equal (earwig-test-command "* A\n* B|\n" #'org-mode "new heading before the heading with a")
                 "* \n* A\n* B\n"))
  (should (equal (earwig-test-command "- milk\n- eggs|\n" #'org-mode
                                      "new item before the item with eggs")
                 "- milk\n- \n- eggs\n"))
  (should (equal (earwig-test-command "- milk\n- eggs|\n" #'org-mode
                                      "add an item under the item with milk")
                 "- milk\n  - \n- eggs\n"))
  ;; Dictation fills it
  (should (equal (earwig-test-buffer "* A\n* B|\n" #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "new heading before the heading with b"))
                   (earwig-insert-dictation (list "next steps.") (current-buffer) (point)))
                 "* A\n* Next steps\n* B\n"))
  ;; Without that heading, the words are the new heading's title
  (should (equal (earwig-test-command "* A|\n" #'org-mode "new heading after the heading with zebra")
                 "* A\n* After the heading with zebra\n"))
  (should (equal (earwig-test-command "First.\n\nSecond however here.|" #'text-mode
                                      "new paragraph before however")
                 "First.\n\nSecond\n\n\n\nhowever here.")))

(defconst earwig-test-continue-text
  "Sentence one. Sentence t|wo. Sentence three.\n\nOther para."
  "Text for \"continue\", point in the second sentence.")

(defun earwig-test-continue (command &optional dictation text mode)
  "Return TEXT after the voice COMMAND, with | where it leaves point.
Or with DICTATION inserted there, as it would be.  TEXT is
`earwig-test-continue-text' by default, MODE `text-mode'.  The command
must ask for dictation to start."
  (let ((sentence-end-double-space nil)
        (earwig--dictate-after-command nil))
    (earwig-test-buffer (or text earwig-test-continue-text) (or mode #'text-mode)
      (let ((inhibit-message t))
        (earwig-run-command command))
      (should earwig--dictate-after-command)
      (if dictation
          (earwig--insert-transcription dictation (point-marker))
        (insert "|")))))

(ert-deftest earwig-test-continue ()
  (pcase-dolist (`(,command . ,expected)
                 '(("continue this sentence" . "Sentence one. Sentence two|. Sentence three.")
                   ("continue sentence" . "Sentence one. Sentence two|. Sentence three.")
                   ("add to this sentence" . "Sentence one. Sentence two|. Sentence three.")
                   ("continue last sentence" . "Sentence one|. Sentence two. Sentence three.")
                   ("continue previous sentence" . "Sentence one|. Sentence two. Sentence three.")
                   ("continued previous sentence" . "Sentence one|. Sentence two. Sentence three.")
                   ("continue next sentence" . "Sentence one. Sentence two. Sentence three|.")
                   ("continue the last sentence of this paragraph"
                    . "Sentence one. Sentence two. Sentence three|.")
                   ("continue paragraph" . "Sentence one. Sentence two. Sentence three.|")
                   ("continue this line" . "Sentence one. Sentence two. Sentence three.|")
                   ("continue after this sentence" . "Sentence one. Sentence two.| Sentence three.")
                   ("add after this sentence" . "Sentence one. Sentence two.| Sentence three.")
                   ("continue before this sentence" . "Sentence one. |Sentence two. Sentence three.")
                   ("continue at the start of this sentence"
                    . "Sentence one. |Sentence two. Sentence three.")
                   ("add to the start of this sentence"
                    . "Sentence one. |Sentence two. Sentence three.")
                   ("continue" . "Sentence one. Sentence t|wo. Sentence three.")
                   ("keep going" . "Sentence one. Sentence t|wo. Sentence three.")
                   ("continue at the top" . "|Sentence one. Sentence two. Sentence three.")))
    (should (equal (earwig-test-continue command)
                   (concat expected "\n\nOther para."))))
  (should (equal (earwig-test-continue "continue at the end")
                 "Sentence one. Sentence two. Sentence three.\n\nOther para.|"))
  (should (equal (earwig-test-continue "continue after this paragraph")
                 "Sentence one. Sentence two. Sentence three.\n\n|\n\nOther para."))
  (should (equal (earwig-test-continue "continue after this line")
                 "Sentence one. Sentence two. Sentence three.\n|\n\nOther para."))
  ;; Inside closing quotes and emphasis
  (should (equal (earwig-test-continue "continue this sentence" nil "He said \"Go|.\" Then *done.*")
                 "He said \"Go|.\" Then *done.*"))
  (should (equal (earwig-test-continue "continue next sentence" nil "He said \"G|o.\" Then *done.*")
                 "He said \"Go.\" Then *done|.*"))
  ;; "go into" goes there too, without dictating
  (let ((earwig--dictate-after-command nil)
        (sentence-end-double-space nil))
    (should (equal (earwig-test-buffer earwig-test-continue-text #'text-mode
                     (let ((inhibit-message t))
                       (earwig-run-command "go into this sentence"))
                     (should-not earwig--dictate-after-command)
                     (insert "|"))
                   "Sentence one. Sentence two|. Sentence three.\n\nOther para.")))
  ;; "add to" a heading dictates at the end of its own text
  (should (equal (earwig-test-continue "add to the heading with budget" nil earwig-test-org #'org-mode)
                 (string-replace "Numbers are in." "Numbers are in.|"
                                 (string-replace "|" "" earwig-test-org)))))

(ert-deftest earwig-test-continue-dictation ()
  (pcase-dolist (`(,command ,dictation ,expected)
                 '(("continue this sentence" "And more." "Sentence two and more.")
                   ;; Its question mark takes the period's place
                   ("continue this sentence" "Or is it?" "Sentence two or is it?")
                   ("continue before this sentence" "And more." "And more. Sentence two.")
                   ("continue after this sentence" "And more." "Sentence two. And more.")
                   ;; The sentence goes on after it, without its capital
                   ("continue at the start of this sentence" "Honestly," "Honestly, sentence two.")
                   ("continue at the start of this sentence" "So I" "So I sentence two.")))
    (should (equal (earwig-test-continue command dictation)
                   (format "Sentence one. %s Sentence three.\n\nOther para." expected))))
  (should (equal (earwig-test-continue "continue paragraph" "And more.")
                 "Sentence one. Sentence two. Sentence three. And more.\n\nOther para."))
  (should (equal (earwig-test-continue "continue after this paragraph" "And more.")
                 "Sentence one. Sentence two. Sentence three.\n\nAnd more.\n\nOther para."))
  ;; A name keeps its capital
  (let ((earwig-keep-capitalized '("Sentence")))
    (should (equal (earwig-test-continue "continue at the start of this sentence" "Honestly,")
                   "Sentence one. Honestly, Sentence two. Sentence three.\n\nOther para.")))
  (should (equal (earwig-test-continue "continue after this item" "Eggs."
                                       "- Milk\n- Br|ead\n- Honey\n" #'org-mode)
                 "- Milk\n- Bread\n- Eggs\n- Honey\n")))

(ert-deftest earwig-test-continue-left-off ()
  (let ((earwig--last-dictation nil))
    (should-error (earwig-cmd-continue-left-off) :type 'user-error)
    (with-temp-buffer
      (insert "One. Two. Three.")
      (setq earwig--last-dictation (list (copy-marker 6) (copy-marker 10) "Two."))
      (goto-char (point-max))
      (let ((inhibit-message t)
            (earwig--dictate-after-command nil))
        (earwig-run-command "continue where I left off")
        (should earwig--dictate-after-command))
      (should (= (point) 10)))))

(ert-deftest earwig-test-continue-starts-dictation ()
  (let ((sentence-end-double-space nil)
        (recording nil)
        started)
    (cl-letf (((symbol-function 'earwig--recording-p) (lambda () recording))
              ((symbol-function 'earwig--toggle-recording)
               (lambda (mode) (push (list mode (current-buffer) (point)) started))))
      (earwig-test-buffer earwig-test-continue-text #'text-mode
        (set-window-buffer (selected-window) (current-buffer))
        (let ((inhibit-message t))
          (earwig--run-command-in "continue this sentence" (current-buffer))
          (should (equal started (list (list 'dictate (current-buffer) 27))))
          ;; Not for other commands
          (setq started nil)
          (earwig--run-command-in "go to line 1" (current-buffer))
          (should-not started)
          (goto-char 27)
          ;; While dictating, dictation just goes on there
          (setq started nil
                recording t)
          (earwig--run-command-in "continue next sentence" (current-buffer))
          (should-not started)
          (should (= (point) 43))
          (should-not earwig--dictate-after-command))))))

(ert-deftest earwig-test-stop-dictation ()
  (let ((sentence-end-double-space nil)
        (recording t)
        (stopped 0)
        started)
    (cl-letf (((symbol-function 'earwig-stream-recording-p) (lambda () recording))
              ((symbol-function 'earwig--recording-p) (lambda () recording))
              ((symbol-function 'earwig-stream-stop) (lambda () (cl-incf stopped)))
              ((symbol-function 'earwig--toggle-recording) (lambda (mode) (push mode started))))
      (earwig-test-buffer "One two three|" #'text-mode
        (set-window-buffer (selected-window) (current-buffer))
        (let ((inhibit-message t))
          (earwig--run-command-in "stop dictation" (current-buffer))
          (should (= stopped 1))
          ;; After the commands before it have run
          (earwig--run-command-in "delete last word and then stop dictating" (current-buffer))
          (should (= stopped 2))
          (should (equal (buffer-string) "One two"))
          ;; Stopping wins over continuing
          (earwig--run-command-in "continue this sentence and then stop dictation" (current-buffer))
          (should (= stopped 3))
          (should-not started)
          (should-not earwig--stop-after-command)
          (should-not earwig--dictate-after-command)
          ;; Not while not dictating
          (setq recording nil)
          (earwig--run-command-in "stop dictation" (current-buffer))
          (should (= stopped 3))
          (should-error (earwig-cmd-stop-dictation) :type 'user-error)))))
  ;; "stop" alone isn't a command
  (should-not (earwig-find-command "stop")))

(ert-deftest earwig-test-go-into-focus-where ()
  (should (equal (earwig-test-buffer earwig-test-org #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "go into the heading with budget"))
                   (should (looking-back "Numbers are in\\." nil)))
                 (string-replace "|" "" earwig-test-org)))
  ;; An empty body gets a line of its own, after the planning line
  (should (equal (earwig-test-buffer "* A\nSCHEDULED: <2026-11-24 Tue>\n* B|\n" #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "go into the heading with a"))
                   (insert "Text"))
                 "* A\nSCHEDULED: <2026-11-24 Tue>\nText\n* B\n"))
  (should (equal (earwig-test-buffer earwig-test-org #'org-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "focus on the section with budget")
                     (should (equal (buffer-string)
                                    "** Budget review\nNumbers are in.\n*** Open questions\nWho pays?\n"))
                     (earwig-run-command "replace numbers with digits everywhere and then show everything")))
                 (string-replace "Numbers" "Digits" (string-replace "|" "" earwig-test-org))))
  (let ((earwig-flash t)
        (earwig-flash-duration 2.5)
        times)
    (earwig-test-buffer "a meow b meow c|" #'text-mode
      (let ((inhibit-message t))
        (cl-letf* ((run-at-time (symbol-function 'run-at-time))
                   ((symbol-function 'run-at-time)
                    (lambda (time &rest args) (push time times) (apply run-at-time time args))))
          (earwig-run-command "where is every meow")))
      (should (equal times '(2.5 2.5)))
      (should (= (length (cl-remove-if-not (lambda (o) (eq (overlay-get o 'face) 'earwig-flash))
                                           (overlays-in (point-min) (point-max))))
                 2)))))

(ert-deftest earwig-test-links ()
  (let (opened)
    (cl-letf (((symbol-function 'browse-url) (lambda (url &rest _) (setq opened url))))
      (earwig-test-buffer "See https://example.com/a and https://example.org/roadmap now.|"
          #'text-mode
        (let ((inhibit-message t))
          (earwig-run-command "open the link with roadmap")))
      (should (equal opened "https://example.org/roadmap"))
      (earwig-test-buffer "Plain. See https://example.com/a now.|" #'text-mode
        (let ((inhibit-message t))
          (earwig-run-command "open the link in this line")))
      (should (equal opened "https://example.com/a")))
    (should (equal (earwig-test-region "Budget: see [[https://x.org][the roadmap]] now.|" #'org-mode
                                       "select the link with roadmap")
                   "[[https://x.org][the roadmap]]"))))

;;;; Composable targets

(defconst earwig-test-chain "* Plans
Some plans| here. The moonbase is near.

Second para with moonbase. Another sentence here.

Third para without it.
- one first item
  - sub item
- two moonbase item
** Budget review
Numbers are in. Moonbase costs.
** Timeline
It is late.
** Extras
* Other
See [[https://x.org/report.pdf][Annual report]] and [[https://y.org/plan][the plan]].
"
  "An Org buffer for the tests of composable targets.")

(ert-deftest earwig-test-chain-grammar ()
  "Selectors chain with \"in\" or \"of\" to any depth, each the scope of the one before."
  (should (equal (earwig-find-command "delete the first word of the second sentence of this paragraph")
                 `(earwig-say-edit
                   delete
                   ,(earwig-test-target
                     `(units (range (1 . start) (1 . start)) "word" nil
                             ,(earwig-test-target
                               `(units (range (2 . start) (2 . start)) "sentence" nil
                                       ,(earwig-test-target
                                         '(units (this) "paragraph" nil nil)))))))))
  ;; Ranges of units, not the words "the third" through "fifth words"
  (should (equal (earwig-find-command "select the third through the fifth word")
                 `(earwig-say-edit select ,(earwig-test-target
                                            '(units (range (3 . start) (5 . start)) "word" nil nil)))))
  ;; A filter, then a scope; plurals are every one; ordinals in digits
  (should (equal (earwig-find-command "select the sentence with moonbase in the 21st paragraph")
                 `(earwig-say-edit select
                                   ,(earwig-test-target
                                     `(units nil "sentence" (with "moonbase")
                                             ,(earwig-test-target
                                               '(units (range (21 . start) (21 . start))
                                                       "paragraph" nil nil)))))))
  (should (equal (earwig-find-command "delete the paragraphs without moonbase")
                 `(earwig-say-edit delete ,(earwig-test-target
                                            '(units (every) "paragraph" (without "moonbase") nil)))))
  ;; The body of a heading in a chain
  (should (equal (earwig-find-command "select the first sentence of the body of the heading with budget")
                 `(earwig-say-edit select
                                   ,(earwig-test-target
                                     `(units (range (1 . start) (1 . start)) "sentence" nil
                                             ,(earwig-test-target
                                               `(body ,(earwig-test-target
                                                        '(units nil "heading" (with "budget") nil))))))))))

(ert-deftest earwig-test-natural-containers ()
  "Without a scope, a unit is counted in its natural container; a filter widens it."
  (let ((sentence-end-double-space nil)
        (org earwig-test-chain))
    ;; A word in its sentence, a sentence in its paragraph, a paragraph in the heading's text
    (should (equal (earwig-test-region org #'org-mode "select the second word") "plans"))
    (should (equal (earwig-test-region org #'org-mode "select the first sentence") "Some plans here."))
    (should (equal (earwig-test-region org #'org-mode "select the second paragraph")
                   "Second para with moonbase. Another sentence here."))
    ;; A list is one paragraph, an item's own text one for its sentences
    (should (equal (earwig-test-region org #'org-mode "select the fourth paragraph")
                   "- one first item\n  - sub item\n- two moonbase item"))
    ;; Siblings for ordinals: Extras is the third under Plans
    (should (equal (earwig-test-region org #'org-mode "select the third heading of the section with plans")
                   "Extras"))
    (should (equal (earwig-test-region org #'org-mode "select the second item of the section with plans")
                   "- two moonbase item"))
    ;; Filter first, then count, widening from the paragraph to the heading's text
    (should (equal (earwig-test-region org #'org-mode "select the second sentence with moonbase")
                   "Second para with moonbase."))
    (should (equal (earwig-test-region org #'org-mode "select the first sentence with moonbase")
                   "The moonbase is near."))
    ;; "last" alone is before point; with a filter or scope, from the end
    (should (equal (earwig-test-region org #'org-mode "select the last two words") "Some plans"))
    (should (equal (earwig-test-region org #'org-mode "select the last sentence of the second paragraph")
                   "Another sentence here."))
    (should (equal (earwig-test-region org #'org-mode
                                       "select the second to last sentence with moonbase in the section with plans")
                   "two moonbase item"))
    ;; Reversed ranges are swapped
    (should (equal (earwig-test-region "One two three four five six.|" #'text-mode
                                       "select the fifth through third words")
                   "three four five"))))

(ert-deftest earwig-test-chain-targets ()
  (let ((sentence-end-double-space nil)
        (org earwig-test-chain))
    (should (equal (earwig-test-region org #'org-mode
                                       "select the sentence with moonbase in the second paragraph")
                   "Second para with moonbase."))
    (should (equal (earwig-test-region org #'org-mode
                                       "select the first word of the second sentence of the second paragraph")
                   "Another"))
    (should (equal (earwig-test-region org #'org-mode
                                       "select moonbase in the first sentence of the second paragraph")
                   "moonbase"))
    (should (equal (earwig-test-region org #'org-mode
                                       "select the first sentence of the body of the heading with budget")
                   "Numbers are in."))
    (should (equal (earwig-test-region org #'org-mode
                                       "select everything under the second heading of this section")
                   "It is late."))
    ;; A plural scope is each of its parts, skipping those with too few
    (should (equal (earwig-test-command "One a. Two b.\n\nThree c.\n\nFour d. Five e.|" #'text-mode
                                        "uppercase the second sentence of every paragraph")
                   "One a. TWO B.\n\nThree c.\n\nFour d. FIVE E."))
    ;; An item's own text, not its sub-items
    (should (equal (earwig-test-command "- one a\n  - two b\n- three c|\n" #'org-mode
                                        "uppercase the first word of every item")
                   "- ONE a\n  - TWO b\n- THREE c\n"))
    ;; "this" in a scope only if point is there; "next" from point in it
    (should-not (earwig-test-region org #'org-mode "select this sentence in the second paragraph"))
    (should (equal (earwig-test-region org #'org-mode "select the next sentence in the second paragraph")
                   "Second para with moonbase."))
    ;; From one target to another
    (should (equal (earwig-test-region org #'org-mode
                                       "select the second sentence through the end of the second paragraph")
                   "The moonbase is near.\n\nSecond para with moonbase. Another sentence here."))
    ;; Overlapping parts are one
    (should (equal (earwig-test-command "one two three|" #'text-mode
                                        "delete the first two words and the second word")
                   "three"))))

(ert-deftest earwig-test-filters ()
  (let ((sentence-end-double-space nil)
        (org earwig-test-chain))
    (should (equal (earwig-test-region org #'org-mode "select the sentence ending with near")
                   "The moonbase is near."))
    (should (equal (earwig-test-region org #'org-mode "select the sentence starting with another")
                   "Another sentence here."))
    ;; Parts of words for the unit "word", whole words for others
    (should (equal (earwig-test-region org #'org-mode "select the word starting with moon") "moonbase"))
    (should (equal (earwig-test-region org #'org-mode "select the word containing oonb") "moonbase"))
    (should-not (earwig-test-region org #'org-mode "select the sentence starting with moon"))
    ;; Without, and every one with a filter
    (should (equal (error-message-string
                    (should-error (earwig-test-buffer org #'org-mode
                                    (earwig-cmd-edit 'select (earwig-test-target
                                                              '(units nil "sentence" (with "zebras") nil))))
                                  :type 'user-error))
                   "No sentence with \"zebras\" here"))
    (should (equal (earwig-test-region org #'org-mode "select the paragraph without moonbase")
                   "Third para without it."))
    (should (equal (earwig-test-command "A moon. B. C moon.|" #'text-mode
                                        "delete every sentence without moon")
                   "A moon. C moon."))
    ;; Several with gaps between: the verb acts on each, select can't
    (should (equal (earwig-test-command "A moon. B. C moon. D moon.|" #'text-mode
                                        "uppercase the first through second sentences with moon")
                   "A MOON. B. C MOON. D moon."))
    (should-not (earwig-test-region "A moon. B. C moon.|" #'text-mode
                                    "select the first through second sentences with moon"))
    ;; Links by their visible text or URL, headings by their title
    (should (equal (earwig-test-region org #'org-mode "select the link ending with pdf")
                   "[[https://x.org/report.pdf][Annual report]]"))
    (should (equal (earwig-test-region org #'org-mode "select the link starting with the")
                   "[[https://y.org/plan][the plan]]"))
    (should (equal (earwig-test-region org #'org-mode "select the heading ending with review")
                   "Budget review"))))

(ert-deftest earwig-test-replace-targets ()
  "\"replace\" takes any target, whose text the new words replace."
  (let ((sentence-end-double-space nil))
    (should (equal (earwig-test-command "One two three.|" #'text-mode "replace the second word with moon")
                   "One moon three."))
    (should (equal (earwig-test-command "Hello there. All done.|" #'text-mode
                                        "replace the second sentence with see you then")
                   "Hello there. See you then."))
    (should (equal (earwig-test-command "A moonbase.\n\nB moonbase and moonbase.|" #'text-mode
                                        "replace moonbase in the second paragraph with base")
                   "A moonbase.\n\nB base and base."))
    ;; A bullet stays, and sub-items
    (should (equal (earwig-test-command "- milk\n- Brian owns it\n  - sub\n- eggs|\n" #'org-mode
                                        "replace the item with brian with Igor owns the thunder")
                   "- milk\n- Igor owns the thunder\n  - sub\n- eggs\n"))
    ;; "the word" is words, even one that's a target
    (should (equal (earwig-test-command "Say this now.|" #'text-mode "replace the word this with that")
                   "Say that now."))
    ;; The words "that" without a region, as before
    (should (equal (earwig-test-command "Not that one.|" #'text-mode "replace that with this")
                   "Not this one."))))

;;;; Headings, lists and joins

(ert-deftest earwig-test-structure-parts ()
  (should (equal (earwig-structure-parts
                  "That's all for now. New heading. Next steps. First we plan it.")
                 '("That's all for now." heading "Next steps. First we plan it."))))

(ert-deftest earwig-test-dictate-structure ()
  (should (equal (earwig-test-buffer "* Notes\nThat's all for now.|" #'org-mode
                   (let ((earwig--mode 'dictate))
                     (earwig-insert-dictation
                      (earwig--process-text "New heading. Next steps. First we plan it. \
New item, buy milk. New item, call mum." (current-buffer) (point))
                      (current-buffer) (point))))
                 "* Notes
That's all for now.
* Next steps
First we plan it.
- Buy milk
- Call mum
")))

(ert-deftest earwig-test-dictate-join-is-words ()
  ;; "join last sentence" changes text already there, so it needs a wake word
  (should-not (earwig-structure-split "Join last sentence." (current-buffer) (point)))
  (with-temp-buffer
    (org-mode)
    (insert "We went to the. Store today.")
    (let ((earwig--mode 'dictate))
      (should (equal (earwig--process-text "Join last sentence." (current-buffer) (point))
                     " Join last sentence.")))))

(ert-deftest earwig-test-join ()
  (should (equal (earwig-test-command "We went to the. Store today.|" #'fundamental-mode
                                      "join last sentence")
                 "We went to the store today."))
  (should (equal (earwig-test-command "I think so. Then we go.|" #'fundamental-mode
                                      "join last sentence with comma")
                 "I think so, then we go.")))

;;;; The mode

(ert-deftest earwig-test-mode ()
  (let ((dictate (caar earwig-toggle-keys))
        (correct (car earwig-correct-keys))
        (earwig-speech-server-autostart nil))
    (unwind-protect
        (progn
          (earwig-mode -1)
          (should-not (eq (key-binding (kbd dictate)) #'earwig-voice-key))
          (earwig-mode 1)
          (should (eq (key-binding (kbd dictate)) #'earwig-voice-key))
          (should (eq (key-binding (kbd "<kp-enter>")) #'earwig-voice-key))
          (should (eq (key-binding (kbd correct)) #'earwig-correct))
          ;; Push-to-talk is off by default
          (should-not (eq (key-binding (kbd "SPC")) #'earwig-voice-key)))
      (earwig-mode -1))
    (should-not (eq (key-binding (kbd dictate)) #'earwig-voice-key))))

(ert-deftest earwig-test-keys ()
  (let ((push-to-talk earwig-push-to-talk-keys)
        (toggle earwig-toggle-keys)
        (correct (car earwig-correct-keys)))
    (unwind-protect
        (progn
          (keymap-set earwig-mode-map "C-c v" #'earwig-dictate)
          (setopt earwig-push-to-talk-keys '(("SPC" . dictate) ("s-f" . command))
                  earwig-toggle-keys '(("<f5>" . dictate)))
          (should-not (keymap-lookup earwig-mode-map "SPC"))
          (should (equal (earwig--mode-keys 'dictate) '("<f5>")))
          (setopt earwig-push-to-talk t)
          (should (eq (keymap-lookup earwig-mode-map "SPC") #'earwig-voice-key))
          (should (eq (keymap-lookup earwig-mode-map "<f5>") #'earwig-voice-key))
          (should-not (keymap-lookup earwig-mode-map (caar toggle)))
          (should (eq (keymap-lookup earwig-mode-map correct) #'earwig-correct))
          ;; A binding of your own stays
          (should (eq (keymap-lookup earwig-mode-map "C-c v") #'earwig-dictate))
          (should (eq (earwig--key-mode (kbd "s-f") earwig-push-to-talk-keys) 'command))
          (should-not (earwig--key-mode (kbd "s-f") earwig-toggle-keys))
          (should (equal (earwig--mode-keys 'dictate) '("<f5>" "SPC"))))
      (keymap-unset earwig-mode-map "C-c v" t)
      (setopt earwig-push-to-talk nil
              earwig-push-to-talk-keys push-to-talk
              earwig-toggle-keys toggle))
    (should (eq (keymap-lookup earwig-mode-map (caar toggle)) #'earwig-voice-key))
    (should-not (keymap-lookup earwig-mode-map "<f5>"))
    (should-not (keymap-lookup earwig-mode-map "SPC"))))

(defmacro earwig-test-presses (&rest body)
  "Run BODY with recording faked; `earwig-test-press' presses a key.
`recording' is the mode being recorded for, if any, and `toggles' how
often recording was started or stopped, `timer' what the last timer
would call.  Starting to record resets `earwig--stream-pushed-to-talk',
as `earwig-stream-start' does."
  (declare (indent 0) (debug t))
  `(let ((recording nil) (toggles 0) (time 100.0) (timer nil)
         (earwig--press nil) (earwig--typed-run nil)
         (earwig--stream-pushed-to-talk nil))
     (cl-letf (((symbol-function 'earwig--hold-now) (lambda () time))
               ((symbol-function 'earwig--recording-p) (lambda () recording))
               ((symbol-function 'earwig--toggle-recording)
                (lambda (mode)
                  (cl-incf toggles)
                  (setq recording (and (not recording) mode))
                  (when recording
                    (setq earwig--stream-pushed-to-talk nil))))
               ((symbol-function 'run-at-time)
                (lambda (_secs _repeat function &rest _) (setq timer function) nil)))
       (cl-flet ((earwig-test-press (key after)
                   (setq time (+ time after)
                         last-command-event (aref (key-parse key) 0))
                   (earwig--voice-key-press (key-parse key))))
         ,@body))))

(ert-deftest earwig-test-push-to-talk ()
  (let ((earwig-push-to-talk t)
        (earwig-push-to-talk-keys '(("s-d" . dictate) ("<f6>" . command) ("SPC" . dictate)))
        (earwig-toggle-keys '(("s-d" . dictate) ("<f5>" . command))))
    ;; Push to talk only: a tap does nothing, a hold records until let go
    (earwig-test-presses
      (earwig-test-press "<f6>" 0)
      (earwig--hold-end)
      (should (= toggles 0))
      (earwig-test-press "<f6>" 0)
      (earwig-test-press "<f6>" 0.5)
      (should (eq recording 'command))
      (earwig-test-press "<f6>" 0.03)
      (earwig--hold-release)
      (should-not recording)
      (should (= toggles 2)))
    ;; Toggle only: a hold is one press, letting go doesn't stop it
    (earwig-test-presses
      (earwig-test-press "<f5>" 0)
      (earwig-test-press "<f5>" 0.5)
      (earwig-test-press "<f5>" 0.03)
      (earwig--hold-release)
      (should (eq recording 'command))
      (should-not earwig--stream-pushed-to-talk)
      (earwig-test-press "<f5>" 2)
      (should-not recording))
    ;; Toggle only: a second tap soon after is a tap, as no repeat follows
    (earwig-test-presses
      (earwig-test-press "<f5>" 0)
      (should (eq recording 'command))
      (earwig-test-press "<f5>" 0.6)
      (should recording)
      (funcall timer)
      (should-not recording)
      (should (= toggles 2)))
    ;; Both: a tap toggles, a hold pushes to talk
    (earwig-test-presses
      (earwig-test-press "s-d" 0)
      (earwig--hold-end)
      (should (eq recording 'dictate))
      (should-not earwig--stream-pushed-to-talk)
      (earwig-test-press "s-d" 2)
      (should-not recording)
      (earwig-test-press "s-d" 2)
      (earwig-test-press "s-d" 0.5)
      (should earwig--stream-pushed-to-talk)
      (earwig--hold-release)
      (should-not recording))
    ;; With push-to-talk off, a key in both is a toggle key only
    (let ((earwig-push-to-talk nil))
      (earwig-test-presses
        (earwig-test-press "s-d" 0)
        (earwig-test-press "s-d" 0.5)
        (earwig--hold-release)
        (should (eq recording 'dictate))))
    ;; A key that types: tapped it types, held it takes that back and records
    (with-temp-buffer
      (earwig-test-presses
        (earwig-test-press "SPC" 0)
        (earwig--hold-end)
        (should (equal (buffer-string) " "))
        (should-not recording)
        (earwig-test-press "SPC" 2)
        (dolist (after '(0.5 0.03 0.03 0.03))
          (earwig-test-press "SPC" after))
        (should (equal (buffer-string) " "))
        (should (eq recording 'dictate))
        (should earwig--stream-pushed-to-talk)
        (earwig--hold-release)
        (should-not recording)))
    ;; Also where a mode types it with a command of its own, as Org does
    (with-temp-buffer
      (org-mode)
      (should (eq (key-binding (kbd "SPC")) 'org-self-insert-command))
      (earwig-test-presses
        (earwig-test-press "SPC" 0)
        (earwig--hold-end)
        (should (equal (buffer-string) " "))
        (earwig-test-press "SPC" 2)
        (dolist (after '(0.5 0.03 0.03 0.03))
          (earwig-test-press "SPC" after))
        (should (equal (buffer-string) " "))
        (should (eq recording 'dictate))
        (earwig--hold-release)
        (should-not recording)))))

;;;; Platforms
;; The Linux branches of earwig-platform.el, run here whatever the
;; system, with `system-type' bound and what the programs would say
;; given as their output.

(defmacro earwig-test-system (system outputs &rest body)
  "Run BODY as if on SYSTEM, a `system-type'.
OUTPUTS is an alist of (PROGRAM . OUTPUT): `earwig--run' gives
\(0 . OUTPUT) for PROGRAM, and fails for any other.  `ran' is the list
of commands run, the last first."
  (declare (indent 2))
  `(let ((system-type ,system)
         (earwig--sox-drivers-cache nil)
         (ran nil))
     (cl-letf (((symbol-function 'earwig--run)
                (lambda (program &rest args)
                  (push (cons program args) ran)
                  (let ((output (assoc program ,outputs)))
                    (if output (cons 0 (cdr output)) (cons -1 "not found"))))))
       ,@body)))

(defconst earwig-test-sox-help
  "SoX v14.4.2\n\nAUDIO FILE FORMATS: 8svx aif raw wav\nPLAYLIST FORMATS: m3u pls\nAUDIO DEVICE DRIVERS: alsa pulseaudio\n\nEFFECTS: allpass band\n"
  "What sox -h says, as on Ubuntu with libsox-fmt-pulse and libsox-fmt-alsa.")

(ert-deftest earwig-test-sox-drivers ()
  (should (equal (earwig--parse-sox-drivers earwig-test-sox-help) '(alsa pulseaudio)))
  (should (equal (earwig--parse-sox-drivers "AUDIO DEVICE DRIVERS: coreaudio\n") '(coreaudio)))
  ;; A sox built without any
  (should-not (earwig--parse-sox-drivers "AUDIO FILE FORMATS: wav\n")))

(ert-deftest earwig-test-audio-driver ()
  (let ((earwig-audio-driver 'auto)
        (drivers '(alsa pulseaudio))
        (pulse t))
    (cl-letf (((symbol-function 'earwig--sox-drivers) (lambda () drivers))
              ((symbol-function 'earwig--pulse-server-p) (lambda () pulse)))
      (let ((system-type 'darwin))
        (should (eq (earwig--audio-driver) 'coreaudio)))
      (let ((system-type 'gnu/linux))
        (should (eq (earwig--audio-driver) 'pulseaudio))
        ;; No sound server: ALSA
        (setq pulse nil)
        (should (eq (earwig--audio-driver) 'alsa))
        ;; A sox without PulseAudio: ALSA
        (setq pulse t drivers '(alsa))
        (should (eq (earwig--audio-driver) 'alsa))
        ;; Chosen
        (let ((earwig-audio-driver 'pulseaudio))
          (should (eq (earwig--audio-driver) 'pulseaudio)))))))

(ert-deftest earwig-test-pulse-server ()
  (let ((dir (make-temp-file "earwig-test-" t)))
    (unwind-protect
        (let ((process-environment (append (list (concat "XDG_RUNTIME_DIR=" dir) "PULSE_SERVER")
                                           process-environment)))
          (should-not (earwig--pulse-server-p))
          (make-directory (expand-file-name "pulse" dir))
          (write-region "" nil (expand-file-name "pulse/native" dir) nil 'silent)
          (should (earwig--pulse-server-p)))
      (delete-directory dir t))))

(ert-deftest earwig-test-record-commands ()
  "The commands recording dictation, on Linux and macOS."
  (let ((earwig-input-device "default")
        (earwig-recorder 'sox)
        (earwig-pulse-latency 30)
        (earwig-audio-driver 'pulseaudio)
        (earwig--stream-dir "/tmp/stream")
        (earwig--stream-input nil)
        (earwig-recording-timeout nil))
    (let ((system-type 'gnu/linux))
      (should (equal (earwig--stream-command)
                     '("env" "PULSE_LATENCY_MSEC=30" "sox" "-S" "-V1" "--buffer" "1920"
                       "-t" "pulseaudio" "default"
                       "-t" "raw" "-r" "16000" "-c" "1" "-b" "16" "-e" "signed-integer"
                       "/tmp/stream/audio.raw")))
      (should (equal (earwig--record-command "/tmp/out.wav")
                     '("env" "PULSE_LATENCY_MSEC=30" "sox" "-S" "-V1" "-t" "pulseaudio" "default"
                       "-r" "16000" "-c" "1" "-b" "16" "/tmp/out.wav")))
      (let ((earwig-recording-timeout 300))
        (should (equal (last (earwig--record-command "/tmp/out.wav") 3)
                       '("trim" "0" "300"))))
      ;; PulseAudio's own latency
      (let ((earwig-pulse-latency nil))
        (should (equal (seq-take (earwig--stream-command) 2) '("sox" "-S"))))
      ;; ALSA, with a device of its own
      (let ((earwig-audio-driver 'alsa)
            (earwig-input-device "hw:CARD=PCH,DEV=0"))
        (should (equal (seq-take (earwig--stream-command) 8)
                       '("sox" "-S" "-V1" "--buffer" "1920" "-t" "alsa" "hw:CARD=PCH,DEV=0")))))
    (let ((system-type 'darwin)
          (earwig-audio-driver 'auto))
      (should (equal (seq-take (earwig--record-command "/tmp/out.wav") 6)
                     '("sox" "-S" "-V1" "-t" "coreaudio" "default"))))))

(ert-deftest earwig-test-record-runs ()
  "The Linux streaming command, through env, records with this sox.
From a file in place of the microphone."
  (skip-unless (and (executable-find "sox") (executable-find "env")))
  (let* ((dir (make-temp-file "earwig-test-" t))
         (input (expand-file-name "tone.wav" dir))
         (system-type 'gnu/linux)
         (earwig-audio-driver 'pulseaudio)
         (earwig-pulse-latency 30)
         (earwig--stream-dir dir)
         (earwig--stream-input (list input)))
    (unwind-protect
        (progn
          (call-process "sox" nil nil nil "-n" "-r" "16000" "-c" "1" "-b" "16"
                        input "synth" "0.5" "sine" "440")
          (let ((command (earwig--stream-command)))
            (should (equal (car command) "env"))
            (should (eql (apply #'call-process (car command) nil nil nil (cdr command)) 0)))
          ;; Half a second of 16 kHz, 16-bit samples
          (should (= (file-attribute-size (file-attributes (earwig--stream-raw))) 16000)))
      (delete-directory dir t))))

(ert-deftest earwig-test-recorder-stopped ()
  (let ((system-type 'gnu/linux))
    (should (earwig--recorder-stopped-p "interrupt\n"))
    (should (earwig--recorder-stopped-p "finished\n"))
    (should-not (earwig--recorder-stopped-p "exited abnormally with code 255\n"))
    (should-not (earwig--recorder-stopped-p "exited abnormally with code 2\n"))
    (should-not (earwig--recorder-stopped-p "killed\n")))
  (let ((system-type 'windows-nt))
    (should (earwig--recorder-stopped-p "killed\n"))))

(ert-deftest earwig-test-default-keys ()
  (let ((system-type 'gnu/linux))
    (should (equal (earwig--default-keys 'toggle)
                   '(("<f7>" . dictate) ("<kp-0>" . dictate) ("<kp-insert>" . dictate)
                     ("<f8>" . command) ("<kp-enter>" . command))))
    (should (equal (earwig--default-keys 'correct) '("<f9>" "<kp-decimal>" "<kp-delete>")))
    ;; Each a key `keymap-set' takes
    (dolist (key (append (mapcar #'car (earwig--default-keys 'toggle))
                         (earwig--default-keys 'correct)))
      (should (key-valid-p key))))
  (let ((system-type 'darwin))
    (should (equal (caar (earwig--default-keys 'toggle)) "s-d"))
    (should (equal (car (earwig--default-keys 'correct)) "s-e"))
    ;; No NumLock on a Mac
    (should-not (assoc "<kp-insert>" (earwig--default-keys 'toggle)))
    (should-not (member "<kp-delete>" (earwig--default-keys 'correct)))))

(ert-deftest earwig-test-input-devices ()
  (let ((pactl "49\talsa_output.pci-0000_00_1f.3.analog-stereo.monitor\tPipeWire\ts32le 2ch 48000Hz\tSUSPENDED
50\talsa_input.pci-0000_00_1f.3.analog-stereo\tPipeWire\ts32le 2ch 48000Hz\tRUNNING
51\talsa_input.usb-Blue_Yeti-00.analog-stereo\tPipeWire\ts16le 2ch 48000Hz\tSUSPENDED")
        (arecord "null
    Discard all samples (playback) or generate zero samples (capture)
default
    Default ALSA Output (currently PipeWire Media Server)
sysdefault:CARD=PCH
    HDA Intel PCH, ALC257 Analog
    Default Audio Device
hw:CARD=PCH,DEV=0
    HDA Intel PCH, ALC257 Analog
    Direct hardware device without any conversions"))
    (should (equal (earwig--parse-pactl-sources pactl)
                   '("alsa_input.pci-0000_00_1f.3.analog-stereo"
                     "alsa_input.usb-Blue_Yeti-00.analog-stereo")))
    (should (equal (earwig--parse-arecord-devices arecord)
                   '("default" "sysdefault:CARD=PCH" "hw:CARD=PCH,DEV=0")))
    (should-not (earwig--parse-pactl-sources nil))
    ;; Asked of the sound server sox records from
    (earwig-test-system 'gnu/linux `(("pactl" . ,pactl) ("arecord" . ,arecord))
      (let ((earwig-audio-driver 'pulseaudio))
        (should (= (length (earwig--input-devices)) 2))
        (should (equal (car ran) '("pactl" "list" "short" "sources"))))
      (let ((earwig-audio-driver 'alsa))
        (should (= (length (earwig--input-devices)) 3))
        (should (equal (car ran) '("arecord" "-L")))))
    ;; Neither installed
    (earwig-test-system 'gnu/linux nil
      (let ((earwig-audio-driver 'pulseaudio))
        (should-not (earwig--input-devices))))))

(ert-deftest earwig-test-key-repeat-linux ()
  (should (equal (earwig--parse-xset-repeat "Keyboard Control:
  auto repeat:  on    key click percent:  0    LED mask:  00000000
  auto repeat delay:  660    repeat rate:  25
  auto repeating keys:  00ffffffdffffbbf")
                 '(660 . 40)))
  (should (eq (earwig--parse-xset-repeat "  auto repeat:  off    key click percent:  0
  auto repeat delay:  660    repeat rate:  25")
              'off))
  (should-not (earwig--parse-xset-repeat nil))
  (should (eql (earwig--parse-gsettings-number "uint32 500") 500))
  (let ((x11 '("DISPLAY=:0" "WAYLAND_DISPLAY"))
        (gnome '("WAYLAND_DISPLAY=wayland-0" "XDG_CURRENT_DESKTOP=ubuntu:GNOME"))
        (kde '("WAYLAND_DISPLAY=wayland-0" "XDG_CURRENT_DESKTOP=KDE"))
        (sway '("WAYLAND_DISPLAY=wayland-1" "XDG_CURRENT_DESKTOP=sway")))
    (cl-flet ((repeat (env outputs)
                (let ((process-environment (append env process-environment)))
                  (earwig-test-system 'gnu/linux outputs
                    (earwig--key-repeat)))))
      ;; X11: from the X server
      (should (equal (repeat x11 '(("xset" . "  auto repeat delay:  250    repeat rate:  30")))
                     '(250 . 33)))
      ;; Wayland: from the desktop
      (cl-letf (((symbol-function 'earwig--run)
                 (lambda (_program &rest args)
                   (cons 0 (pcase (car (last args))
                             ("repeat" "true")
                             ("delay" "uint32 500")
                             ("repeat-interval" "uint32 30"))))))
        (let ((process-environment (append gnome process-environment))
              (system-type 'gnu/linux))
          (should (equal (earwig--key-repeat) '(500 . 30)))))
      (cl-letf (((symbol-function 'earwig--run)
                 (lambda (_program &rest args) (cons 0 (if (equal (car (last args)) "false") "false" "x"))))
                ((symbol-function 'earwig--run-output)
                 (lambda (_program &rest args) (and (equal (car (last args)) "repeat") "false"))))
        (let ((process-environment (append gnome process-environment))
              (system-type 'gnu/linux))
          (should (eq (earwig--key-repeat) 'off))))
      (cl-letf (((symbol-function 'executable-find)
                 (lambda (name &rest _) (and (equal name "kreadconfig6") "/usr/bin/kreadconfig6")))
                ((symbol-function 'earwig--run)
                 (lambda (_program &rest args)
                   (cons 0 (if (member "RepeatDelay" args) "600" "25.0")))))
        (let ((process-environment (append kde process-environment))
              (system-type 'gnu/linux))
          (should (equal (earwig--key-repeat) '(600 . 40)))))
      ;; Another Wayland desktop: not known
      (should-not (repeat sway '(("xset" . "  auto repeat delay:  250    repeat rate:  30")))))))

(ert-deftest earwig-test-check-keyboard-linux ()
  "On Linux there's no press and hold to check, only the key repeat."
  (let ((system-type 'gnu/linux)
        (earwig-hold-initial-window 1.5)
        (earwig-hold-repeat-max 0.2)
        (earwig-hold-release-delay 0.3))
    (cl-letf (((symbol-function 'earwig--key-repeat) (lambda () '(500 . 30))))
      (let ((results (earwig--check-keyboard)))
        (should (equal (mapcar #'cadr results) '("Key repeat")))
        (should (eq (caar results) 'ok))))
    (cl-letf (((symbol-function 'earwig--key-repeat) (lambda () 'off)))
      (should (eq (caar (earwig--check-keyboard)) 'fail)))))

(ert-deftest earwig-test-install-hints ()
  (let ((manager 'apt))
    (cl-letf (((symbol-function 'earwig--package-manager) (lambda () manager))
              ((symbol-function 'earwig--sox-drivers) (lambda () '(alsa))))
      (should (equal (earwig--install-hint "sox") "sudo apt install sox libsox-fmt-pulse libsox-fmt-alsa"))
      (should (equal (earwig--install-hint "curl") "sudo apt install curl"))
      (should (equal (earwig--sox-driver-hint 'pulseaudio) "sudo apt install libsox-fmt-pulse"))
      (setq manager 'dnf)
      (should (equal (earwig--install-hint "sox") "sudo dnf install sox"))
      (should (string-match-p "earwig-audio-driver.*: alsa\\'" (earwig--sox-driver-hint 'pulseaudio)))
      (setq manager nil)
      (should (equal (earwig--install-hint "sox") "install sox"))))
  (let ((system-type 'darwin))
    (should (equal (earwig--install-hint "sox") "brew install sox"))))

(ert-deftest earwig-test-check-tools-linux ()
  "A sox without the driver it records with fails the check."
  (let ((system-type 'gnu/linux)
        (earwig-recorder 'sox)
        (earwig-audio-driver 'pulseaudio))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (name &rest _) (and (member name '("sox" "curl" "apt")) (concat "/usr/bin/" name))))
              ((symbol-function 'earwig--sox-drivers) (lambda () '(alsa))))
      (let ((driver (assoc "Audio driver" (mapcar #'cdr (earwig--check-tools)))))
        (should (string-match-p "no pulseaudio" (nth 1 driver)))
        (should (equal (nth 2 driver) "sudo apt install libsox-fmt-pulse"))))))

;;;; The server

(ert-deftest earwig-test-server-settings ()
  (let ((earwig-speech-server-base-url "http://127.0.0.1:18178/"))
    (should (equal (earwig-server-url "/v1/audio/transcriptions")
                   "http://127.0.0.1:18178/v1/audio/transcriptions"))
    (should (equal (earwig-server--address) '("127.0.0.1" . 18178))))
  (let ((earwig-speech-server-directory "/opt/orukeet")
        (earwig-speech-server-command '(".venv/bin/python" "local_server.py")))
    (should (equal (earwig-server--program) "/opt/orukeet/.venv/bin/python"))
    (let ((earwig-speech-server-command '("whisper-server" "--port" "18178")))
      (should (equal (earwig-server--program) "whisper-server"))))
  ;; Without a command, starting it is up to you
  (let ((earwig-speech-server-command nil)
        (earwig-server--process nil))
    (should-error (earwig-speech-server-start) :type 'user-error)
    (should-not (earwig--check-server-command))))

(ert-deftest earwig-test-server-autostart ()
  "Turning on `earwig-mode' starts the server, unless told not to."
  (let ((started 0)
        (earwig-speech-server-command '("server"))
        (earwig-server--process nil))
    (cl-letf (((symbol-function 'earwig-speech-server-start) (lambda () (cl-incf started)))
              ((symbol-function 'earwig-server--port-in-use-p) #'ignore))
      (unwind-protect
          (progn
            (let ((earwig-speech-server-autostart nil))
              (earwig-mode -1)
              (earwig-mode 1)
              (should (= started 0)))
            (let ((earwig-speech-server-autostart t))
              (earwig-mode -1)
              (earwig-mode 1)
              (should (= started 1))
              ;; Not when one answers already
              (cl-letf (((symbol-function 'earwig-server--port-in-use-p) (lambda () t)))
                (earwig-mode -1)
                (earwig-mode 1)
                (should (= started 1)))
              (let ((earwig-speech-server-command nil))
                (earwig-mode -1)
                (earwig-mode 1)
                (should (= started 1)))))
        (earwig-mode -1)))))

;;;; Streaming through the server

(ert-deftest earwig-test-stream-p ()
  "Dictation streams with either recorder; commands never do."
  (dolist (recorder '(sox pincer))
    (let ((earwig-recorder recorder))
      (let ((earwig-streaming t))
        (should (earwig--stream-p 'dictate))
        (should-not (earwig--stream-p 'command)))
      (let ((earwig-streaming nil))
        (should-not (earwig--stream-p 'dictate))))))

(defun earwig-test-frames (&rest runs)
  "Return 16-bit samples for RUNS of (FRAMES . AMPLITUDE), 30 ms frames.
Alternating between plus and minus AMPLITUDE, as a unibyte string."
  (apply #'concat
         (mapcar (lambda (run)
                   (let ((one (earwig--le-bytes (cdr run) 2))
                         (other (earwig--le-bytes (logand (- (cdr run)) 65535) 2)))
                     (apply #'concat (make-list (* (car run) 240) (concat one other)))))
                 runs)))

(ert-deftest earwig-test-command-pause ()
  "A command recorded with a tap stops at a pause after it's complete."
  (let* ((file (make-temp-file "earwig-test-" nil ".wav"))
         (audio nil)
         (write (lambda (&rest runs)
                  (setq audio (apply #'earwig-test-frames runs))
                  (with-temp-buffer
                    (set-buffer-multibyte nil)
                    (insert (earwig--wav-header (length audio)) audio)
                    (let ((coding-system-for-write 'no-conversion))
                      (write-region nil nil file nil 'silent)))))
         (earwig--record-file file)
         (earwig--record-process 'recorder)
         (earwig--stream-pushed-to-talk nil)
         (earwig--record-auto-stop t)
         (earwig-command-pause 1.0)
         (earwig-unfinished-command-pause 2.0)
         (earwig--auto-stop-timer nil)
         (earwig--auto-stop-read 0)
         (earwig--auto-stop-levels nil)
         (earwig--auto-stop-speech nil)
         (earwig--auto-stop-quiet 0)
         (earwig--auto-stop-speech-end 0)
         (earwig--preview-size 0)
         (earwig--preview-heard nil)
         (earwig--record-final nil)
         (earwig--record-wake nil)
         (speech '((60 . 20) (30 . 3000) (20 . 20) (30 . 3000)))
         (heard (lambda (raw) (setq earwig--preview-heard (cons raw (length audio)))))
         previews stopped)
    (unwind-protect
        (cl-letf (((symbol-function 'process-live-p) (lambda (proc) (eq proc 'recorder)))
                  ((symbol-function 'earwig--stop-recorder) (lambda (_) (setq stopped t)))
                  ((symbol-function 'earwig--preview-tick)
                   (lambda ()
                     (cl-incf previews)
                     (setq earwig--preview-size (length audio)))))
          (setq previews 0)
          ;; Silence before speaking doesn't stop it
          (funcall write '(60 . 20))
          (earwig--auto-stop-tick)
          (should-not stopped)
          ;; A pause beginning has what's said transcribed right away
          (apply write (append speech '((15 . 20))))
          (earwig--auto-stop-tick)
          (should earwig--auto-stop-speech)
          (should (= previews 1))
          (should-not stopped)
          ;; Long enough, but not yet a command: it waits
          (apply write (append speech '((40 . 20))))
          (funcall heard "Go to line.")
          (earwig--auto-stop-tick)
          (should-not stopped)
          ;; A command, but heard before the last of it was said
          (setq earwig--preview-heard (cons "Go to top." 100))
          (earwig--auto-stop-tick)
          (should-not stopped)
          ;; A command, all of it: it stops
          (funcall heard "Go to top.")
          (earwig--auto-stop-tick)
          (should stopped)
          ;; and runs as heard, without transcribing it again
          (should (equal earwig--record-final "Go to top."))
          ;; Nor does a chain word at the end, until the longer pause
          (setq stopped nil
                earwig--record-final nil)
          (funcall heard "Select last sentence and then.")
          (earwig--auto-stop-tick)
          (should-not stopped)
          (apply write (append speech '((67 . 20))))
          (earwig--auto-stop-tick)
          (should stopped)
          ;; It's transcribed again, as the preview isn't the whole command
          (should-not earwig--record-final)
          ;; A cancel word ends it too
          (should (let ((earwig--preview-heard (cons "Go to, never mind." 1.0e9)))
                    (earwig--command-heard-complete-p)))
          ;; Not pushed to talk, which stops when the key is let go
          (setq stopped nil
                earwig--auto-stop-read 0
                earwig--auto-stop-levels nil
                earwig--auto-stop-speech nil
                earwig--auto-stop-quiet 0
                earwig--stream-pushed-to-talk t)
          (earwig--auto-stop-tick)
          (should-not stopped))
      (delete-file file))))

(ert-deftest earwig-test-follow-point ()
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "one two")
    (let ((marker (copy-marker 4)))
      (goto-char 4)
      (should-not (earwig--follow-point marker))
      (goto-char (point-max))
      (should (earwig--follow-point marker))
      (should (= marker (point-max)))
      ;; In a terminal, only to another buffer
      (cl-letf (((symbol-function 'earwig--terminal-p) #'always))
        (goto-char 1)
        (should-not (earwig--follow-point marker))
        (with-temp-buffer
          (set-window-buffer nil (current-buffer))
          (should (earwig--follow-point marker))
          (should (eq (marker-buffer marker) (current-buffer))))))))

(defmacro earwig-test-streaming (&rest body)
  "Run BODY as if streaming dictation into the current buffer at point."
  `(let ((earwig--stream-dir (make-temp-file "earwig-test-" t))
         (earwig--stream-process nil)
         (earwig--stream-target (copy-marker (point) t))
         (earwig--stream-join nil)
         (earwig--stream-moves nil)
         (earwig--stream-segment-start 0)
         (earwig--stream-speech nil)
         (earwig--stream-queue nil)
         (earwig--stream-change-group nil)
         (earwig--stream-overlay nil)
         (earwig--stream-provisional-for nil)
         (earwig--stream-provisional-raw nil)
         (earwig--stream-flushed nil)
         (earwig--stream-pushed-to-talk nil)
         (earwig--stream-read 0)
         (earwig--stream-levels nil)
         (earwig--stream-quiet 0)
         (earwig--stream-loud 0)
         (earwig--stream-speech-end 0)
         (earwig--stream-provisional-time 0)
         (earwig--stream-provisional-end 0)
         (earwig--stream-provisional-duration 0)
         (earwig--stream-curl nil)
         (earwig--stream-heard nil)
         (earwig--stream-commands nil)
         (earwig--stream-heard-cache nil)
         (earwig--stream-count 0)
         (earwig--command-heard nil)
         (earwig--last-dictation nil)
         (earwig--mode 'dictate))
     (unwind-protect
         ;; Recording, unless BODY says otherwise
         (cl-letf (((symbol-function 'earwig-stream-recording-p) #'always))
           ,@body)
       (when earwig--stream-dir
         (delete-directory earwig--stream-dir t)))))

(ert-deftest earwig-test-stream-follow-point ()
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (buffer-enable-undo)
    (insert "First.\n\nLast.")
    (undo-boundary)
    (goto-char 7)
    (earwig-test-streaming
     (earwig--stream-insert "Two." 0)
     (earwig--stream-insert "Three." 100)
     ;; A click elsewhere, before speaking again, takes the dictation along
     (setq earwig--stream-segment-start 200)
     (goto-char (point-max))
     (earwig--stream-insert "Four." 200)
     (should (equal (buffer-string) "First. Two. Three.\n\nLast. Four."))
     (should (= (point) (point-max)))
     ;; "scratch that" takes back what was said here only
     (should (equal (nth 2 earwig--last-dictation) " Four."))
     (earwig--stream-finish)
     ;; and so does undo
     (let ((last-command nil))
       (undo))
     (should (equal (buffer-string) "First. Two. Three.\n\nLast.")))))

(ert-deftest earwig-test-stream-spoken-before-moving ()
  "What was said before point moved goes where it was said."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "First.\n\nLast.")
    (goto-char 7)
    (earwig-test-streaming
     (let ((earwig-stream-provisional t))
       ;; Speaking the segment at byte 0, with its provisional text shown
       (setq earwig--stream-speech t)
       (earwig--stream-show-provisional "Two" 0)
       (should (= (overlay-start earwig--stream-overlay) 7))
       ;; A click elsewhere while it's still provisional
       (goto-char (point-max))
       (earwig--stream-follow-point)
       (earwig--stream-show-provisional "Two." 0)
       (should (= (overlay-start earwig--stream-overlay) 7))
       ;; The pause ends it; its final text goes where it was said
       (setq earwig--stream-segment-start 100
             earwig--stream-speech nil)
       (earwig--stream-insert "Two." 0)
       (should (equal (buffer-string) "First. Two.\n\nLast."))
       (should (= (point) (point-max)))
       ;; What's said after the click goes there
       (earwig--stream-show-provisional "Three" 100)
       (should (= (overlay-start earwig--stream-overlay) (point-max)))
       (earwig--stream-insert "Three." 100)
       (should (equal (buffer-string) "First. Two.\n\nLast. Three."))
       (should (equal (nth 2 earwig--last-dictation) " Three."))
       ;; Once recording has stopped, a click no longer moves anything
       (cl-letf (((symbol-function 'earwig-stream-recording-p) #'ignore))
         (setq earwig--stream-segment-start 200)
         (goto-char 1)
         (earwig--stream-insert "Four." 200))
       (should (equal (buffer-string) "First. Two.\n\nLast. Three. Four."))))))

(ert-deftest earwig-test-stream-cut-at-move ()
  "Point moving ends the segment being spoken there, not at the next pause."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "First.\n\nLast.")
    (goto-char 7)
    (earwig-test-streaming
     (let ((earwig--stream-count 0)
           ;; Every loud frame is speech, to keep the frames few
           (earwig-stream-speech-onset 0.03))
       ;; 20 frames measured: quiet ones, then speech with a dip 4 frames back
       (write-region (make-string 19200 0) nil (earwig--stream-raw) nil 'silent)
       (setq earwig--stream-read 19200
             earwig--stream-speech t
             earwig--stream-levels (append '(100 100 100 2 100 100 100 100 100 100)
                                           (make-list 10 2)))
       (goto-char (point-max))
       (earwig--stream-follow-point)
       ;; Cut in the dip; what's said before goes where it was said
       (should (= earwig--stream-segment-start 15840))
       (should (equal (mapcar #'cdr earwig--stream-queue) '(0)))
       (should (equal (mapcar #'car earwig--stream-moves) '(15840)))
       ;; After it, speech still: the next segment is under way
       (should earwig--stream-speech)
       (setq earwig--stream-queue nil)
       (earwig--stream-insert "Two." 0)
       (earwig--stream-insert "Three." 15840)
       (should (equal (buffer-string) "First. Two.\n\nLast. Three."))))))

;;;; Sparing the speech server

(ert-deftest earwig-test-stream-noise-floor ()
  "Near-silence between words doesn't make every sound speech."
  (let ((earwig-stream-noise-floor 10))
    (should-not (earwig--stream-noise (make-list 9 0)))
    (should (= (earwig--stream-noise (make-list 20 0)) 10))
    (should (= (earwig--stream-noise (make-list 20 50)) 50))))

(ert-deftest earwig-test-stream-speech-onset ()
  "Only a sound that stays loud is speech, not a click."
  (earwig-test-streaming
   (let ((earwig-stream-speech-onset 0.15)
         (earwig-stream-speech-ratio 3.0)
         (frame-end 0))
     (cl-flet ((frames (level count)
                 (dotimes (_ count)
                   (cl-incf frame-end earwig--stream-frame-bytes)
                   (earwig--stream-frame level 10 frame-end))))
       ;; A click of 4 frames
       (frames 5 10)
       (frames 1000 4)
       (frames 5 2)
       (should-not earwig--stream-speech)
       (should (= earwig--stream-quiet 16))
       ;; A word: speech from its fifth frame
       (frames 1000 6)
       (should earwig--stream-speech)
       (should (= earwig--stream-quiet 0))
       (should (= earwig--stream-speech-end frame-end))
       ;; A click in the pause after it doesn't end the pause
       (frames 5 10)
       (frames 1000 3)
       (should (= earwig--stream-quiet 13))))))

(ert-deftest earwig-test-stream-max-segment-silence ()
  "A long stretch without speech isn't sent to the server."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig--stream-count 0)
           (earwig-stream-max-segment 1)
           (earwig-stream-provisional t))
       ;; 1.5 s of silence
       (write-region (make-string 48000 0) nil (earwig--stream-raw) nil 'silent)
       (earwig--stream-measure)
       (should-not earwig--stream-queue)
       (should (zerop earwig--stream-count))
       (should-not earwig--stream-speech)
       ;; Past 1 s, at frame 34, all but its last half second was dropped
       (should (= earwig--stream-segment-start (- (* 34 960) 16000)))))))

(ert-deftest earwig-test-stream-provisional-spared ()
  "Provisional passes need new speech, and back off while the server is slow."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-stream-provisional t)
           (earwig-stream-provisional-interval 1.0)
           (earwig-stream-provisional-share 0.5)
           sent)
       (write-region (make-string 64000 0) nil (earwig--stream-raw) nil 'silent)
       (cl-letf (((symbol-function 'earwig--stream-request)
                  (lambda (_file _callback &optional _label) (push (float-time) sent))))
         (setq earwig--stream-speech t)
         ;; Speech ended before the audio the last pass reached
         (setq earwig--stream-speech-end 30000
               earwig--stream-provisional-end 32000)
         (earwig--stream-maybe-provisional 48000)
         (should-not sent)
         ;; New speech since then
         (setq earwig--stream-speech-end 40000)
         (earwig--stream-maybe-provisional 48000)
         (should (= (length sent) 1))
         ;; The last pass took 1.5 s: none for 3 s after it started
         (setq earwig--stream-speech-end 60000
               earwig--stream-provisional-duration 1.5
               earwig--stream-provisional-time (- (float-time) 2))
         (earwig--stream-maybe-provisional 64000)
         (should (= (length sent) 1))
         (setq earwig--stream-provisional-time (- (float-time) 3.1))
         (earwig--stream-maybe-provisional 64000)
         (should (= (length sent) 2)))))))

(ert-deftest earwig-test-record-final ()
  "A recording a complete preview stopped runs as heard, not transcribed again."
  (let ((earwig--record-final "Go to top.")
        (earwig--record-cancelled nil)
        (earwig--record-file nil)
        (earwig--record-target nil)
        (earwig--record-wake nil)
        (proc (make-pipe-process :name "earwig-test" :buffer (generate-new-buffer " *test*")
                                 :noquery t))
        acted)
    (delete-process proc)
    (cl-letf (((symbol-function 'earwig-server-transcribe)
               (lambda (&rest _) (error "Transcribed again")))
              ((symbol-function 'earwig--record-transcribed)
               (lambda (ok output) (setq acted (list ok output)))))
      (earwig--record-sentinel proc "finished\n"))
    (should (equal acted '(t "Go to top.")))))

;;;; Pincer: commands after the wake word, and the recorder

(require 'earwig-pincer)

(ert-deftest earwig-test-listen-wake-words ()
  "The wake words, one setting: what's said up to them is dropped."
  (let ((earwig-wake-words '("hey jarvis" "zelda")))
    (should (equal (earwig-pincer-after-wake-word "Before. Hey, Jarvis! Delete that.")
                   "Delete that."))
    (should (equal (earwig-pincer-after-wake-word "zelda go to top") "go to top"))
    ;; Not part of a word
    (should (equal (earwig-pincer-after-wake-word "Zeldas go") "Zeldas go"))
    (should (equal (earwig-pincer-after-wake-word "Delete that.") "Delete that."))
    ;; Heard as something else: the commands it ends with
    (should (equal (earwig-pincer-after-wake-word "Zella go to top.") "go to top."))
    (should (equal (earwig-pincer-after-wake-word "Before. Sell the go to top") "go to top"))
    (should (equal (earwig--split-at-wake-word "So that's it. Hey, Jarvis! Go to top.")
                   '("So that's it." . "Go to top.")))
    (should (equal (earwig--split-at-wake-word "Zelda.") '("" . "")))
    (should-not (earwig--split-at-wake-word "Okay, go to top."))
    ;; The same words give commands while dictating, listening or not
    (dolist (earwig-listen-mode '(nil t))
      (should (equal (earwig--strip-wake-word "Hey, Jarvis, delete that") "delete that"))
      (should-not (earwig--strip-wake-word "Okay, delete that"))))
  (let ((earwig-wake-words nil))
    (should-not (earwig--strip-wake-word "Okay, delete that"))
    (should-not (earwig--split-at-wake-word "Okay, delete that"))))

(ert-deftest earwig-test-listen-wake-word-again ()
  "Outside dictation too, the wake word said again starts the next command."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "One\nTwo\nThree")
    (let ((earwig-wake-words '("zelda"))
          (earwig-repeated-wake-word 'next-command)
          (earwig--mode 'command)
          (earwig--record-file nil)
          (earwig--record-wake 0)
          (earwig--preview-heard nil)
          (earwig--auto-stop-speech-end 0)
          later messages)
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (_time _repeat function &rest args) (push (cons function args) later)))
                ((symbol-function 'message)
                 (lambda (format &rest args)
                   (when format (push (apply #'format format args) messages)))))
        ;; Heard as complete once the last command is
        (setq earwig--preview-heard (cons "Before. Zelda, go to line, Zelda, go to top." 1))
        (should (earwig--command-heard-complete-p))
        (setq earwig--preview-heard (cons "Zelda, go to top, Zelda, go to line" 1))
        (should-not (earwig--command-heard-complete-p))
        ;; Not complete before it: dropped, and the next one runs
        (let ((earwig--record-target (point-marker)))
          (earwig--record-transcribed t "Before. Zelda, go to line, Zelda, go to top."))
        (dolist (call (reverse later))
          (apply call))
        (should (= (point) 1))
        (should (member "Voice command dropped, not complete: go to line" messages))
        ;; Complete before it: both run
        (setq later nil)
        (goto-char (point-max))
        (let ((earwig--record-target (point-marker)))
          (earwig--record-transcribed t "Zelda go to top, Zelda go to line three."))
        (dolist (call (reverse later))
          (apply call))
        (should (= (line-number-at-pos) 3))))))

(ert-deftest earwig-test-record-command-where-started ()
  "A command runs where it was started, even if point moved while it was said."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "One two three")
    (let ((earwig-wake-words '("zelda"))
          (earwig--mode 'command)
          (earwig--record-file nil)
          (earwig--record-wake 0)
          (earwig--record-target (point-marker))
          later)
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (_time _repeat function &rest args) (push (cons function args) later))))
        ;; A click while it's said
        (goto-char 1)
        (earwig--record-transcribed t "Zelda, delete last word.")
        (dolist (call (reverse later))
          (apply call))
        (should (equal (string-trim (buffer-string)) "One two"))))))

(ert-deftest earwig-test-stream-command-where-started ()
  "A command after the wake word runs where the dictation was, not where point moved."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "One two three")
    (earwig-test-stream-audio
      (let ((earwig-wake-words '("hey jarvis"))
            (earwig--stream-process (make-process :name "earwig-test-recorder" :command '("cat")
                                                  :connection-type 'pipe :noquery t)))
        (unwind-protect
            (progn
              ;; A click while it's said isn't where it goes
              (setq earwig--stream-commands '((0 . command)))
              (goto-char 1)
              (earwig--stream-follow-point)
              (should-not earwig--stream-moves)
              ;; Nor once it's said, before it runs
              (setq earwig--stream-segment-start 100)
              (earwig--stream-transcribed t "Hey Jarvis, delete last word." 0)
              (earwig-test-run-later)
              (should (equal (string-trim (buffer-string)) "One two")))
          (delete-process earwig--stream-process))))))

(ert-deftest earwig-test-command-shown ()
  "A command that doesn't run shows only its first words, marked as cut."
  (let ((earwig-message-command-words 3))
    (should (equal (earwig--command-shown "go to line" t) "\"go to line\""))
    (should (equal (earwig--command-shown "so I went to the shop" t)
                   "\"so I went…\" [3 more words not shown]"))
    (should (equal (earwig--command-shown "go to line four")
                   "go to line… [1 more word not shown]"))
    (let ((earwig-message-command-words nil))
      (should (equal (earwig--command-shown "so I went to the shop")
                     "so I went to the shop"))))
  (let ((earwig-message-command-words 2)
        messages)
    (with-temp-buffer
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (push (apply #'format format args) messages))))
        (earwig-run-command "banana split with cream")))
    (should (equal messages '("No voice command for \"banana split…\" [2 more words not shown]")))
    ;; "fix command" has all of it
    (should (equal (car earwig--unread-command) "banana split with cream"))))

(ert-deftest earwig-test-voice-undo ()
  "\"undo\" said again undoes further, rather than redoing."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (buffer-enable-undo)
    (insert "One.")
    (undo-boundary)
    (insert " Two.")
    (undo-boundary)
    (let ((inhibit-message t))
      (let ((last-command nil)) (earwig-run-command "undo"))
      (undo-boundary)
      (should (equal (buffer-string) "One."))
      (let ((last-command nil)) (earwig-run-command "undo"))
      (undo-boundary)
      (should (equal (buffer-string) ""))
      (let ((last-command nil)) (earwig-run-command "redo"))
      (should (equal (buffer-string) "One.")))))

(ert-deftest earwig-test-listen-messages ()
  "Listen mode says whether it's on, and for which wake words."
  (let (messages)
    (cl-letf (((symbol-function 'message)
               (lambda (format &rest args) (push (apply #'format format args) messages))))
      (let ((earwig-wake-words '("hey jarvis" "zelda")))
        (earwig-pincer--listening-message))
      (let ((earwig-wake-words nil))
        (earwig-pincer--listening-message)))
    (should (equal (reverse messages)
                   '("Earwig listen mode on: listening for \"hey jarvis\" or \"zelda\""
                     "Earwig listen mode on: listening for nothing: set `earwig-wake-words'")))))

(ert-deftest earwig-test-pincer-wake-while-dictating ()
  "Pincer's wake word while it records dictation cuts it, at its position there."
  (let ((earwig-pincer--recording 'recording)
        (earwig--stream-process 'recording)
        (earwig-pincer--started t)
        (earwig-pincer--from 32000)
        woken)
    (cl-letf (((symbol-function 'earwig-stream-recording-p) #'always)
              ((symbol-function 'earwig-stream-wake)
               (lambda (pos &optional speech) (setq woken (list pos speech)))))
      (earwig-pincer--wake 100000)
      (should (equal woken '(68000 nil)))
      ;; With where the speech it's in starts, as Pincer's VAD says
      (earwig-pincer--wake 100000 90000)
      (should (equal woken '(68000 58000)))
      ;; Not while sox records it
      (setq woken nil)
      (let ((earwig--stream-process 'sox))
        (earwig-pincer--wake 100000))
      (should-not woken))))

(ert-deftest earwig-test-pincer-start-and-log ()
  "Starting Pincer says with what command; its events are logged."
  (let ((earwig-pincer-command '("earwig-pincer" "--model" "hey jarvis"))
        (earwig-input-device nil)
        (earwig-pincer--process nil)
        (earwig-pincer--pending "")
        (messages nil)
        (command nil))
    (earwig-test-logging
     (cl-letf (((symbol-function 'make-process)
                (lambda (&rest args) (setq command (plist-get args :command)) nil))
               ((symbol-function 'message)
                (lambda (format &rest args) (push (apply #'format format args) messages)))
               ((symbol-function 'earwig-pincer--event) #'ignore))
       (earwig-pincer--start)
       (should (equal command '("earwig-pincer" "--model" "hey jarvis" "--device" "default")))
       (should (member "Starting Pincer: earwig-pincer --model \"hey jarvis\" --device default"
                       messages))
       ;; Whole lines only, as they come
       (earwig-pincer--filter nil "{\"event\": \"ready\"}\n{\"event\"")
       (earwig-pincer--filter nil ": \"wake\", \"position\": 8000}\n")
       (should (equal (earwig-test-log-lines)
                      '("pincer    start: earwig-pincer --model \"hey jarvis\" --device default"
                        "pincer<   {\"event\": \"ready\"}"
                        "pincer<   {\"event\": \"wake\", \"position\": 8000}")))))))

(ert-deftest earwig-test-pincer-command ()
  "Pincer starts with the model and threshold, unless the command has them."
  (let ((earwig-pincer-command '("earwig-pincer"))
        (earwig-pincer-model "zelda")
        (earwig-pincer-threshold nil)
        (earwig-input-device "default"))
    (cl-letf (((symbol-function 'executable-find) (lambda (&rest _) nil)))
      ;; The defaults: zelda, with the threshold that suits it
      (should (equal (earwig-pincer--command)
                     '("earwig-pincer" "--model" "zelda" "--threshold" "0.025"
                       "--device" "default")))
      ;; Another model, with Pincer's threshold, or one of your own
      (let ((earwig-pincer-model "hey_jarvis"))
        (should (equal (earwig-pincer--command)
                       '("earwig-pincer" "--model" "hey_jarvis" "--device" "default")))
        (let ((earwig-pincer-threshold 0.3))
          (should (equal (earwig-pincer--command)
                         '("earwig-pincer" "--model" "hey_jarvis" "--threshold" "0.3"
                           "--device" "default")))))
      ;; A file, expanded
      (let ((earwig-pincer-model "~/models/zelda.onnx"))
        (should (equal (nth 2 (earwig-pincer--command))
                       (expand-file-name "~/models/zelda.onnx"))))
      ;; Left to Pincer
      (let ((earwig-pincer-model nil))
        (should (equal (earwig-pincer--command) '("earwig-pincer" "--device" "default"))))
      ;; The command's own win
      (let ((earwig-pincer-command '("earwig-pincer" "--model" "x.onnx" "--threshold" "0.1")))
        (should (equal (earwig-pincer--command)
                       '("earwig-pincer" "--model" "x.onnx" "--threshold" "0.1"
                         "--device" "default"))))
      (let ((earwig-pincer-command '("earwig-pincer" "--model" "zelda")))
        (should (equal (earwig-pincer--command)
                       '("earwig-pincer" "--model" "zelda" "--threshold" "0.025"
                         "--device" "default")))))))

(ert-deftest earwig-test-pincer-stop ()
  "Pincer stopped by hand is gone, with listen mode, and stays stopped, saying how to record."
  (let ((earwig-mode t)
        (earwig-listen-mode t)
        (earwig-recorder 'pincer)
        (earwig-pincer--stopped nil)
        (earwig-pincer--ready t)
        (earwig-pincer--recording nil)
        ;; Exits once its input is closed, as Pincer does
        (earwig-pincer--process (make-process :name "earwig-test-pincer" :command '("cat")
                                              :connection-type 'pipe :noquery t
                                              :sentinel #'earwig-pincer--sentinel))
        (messages nil)
        (started 0))
    (earwig-test-logging
     (cl-letf (((symbol-function 'message)
                (lambda (format &rest args) (push (apply #'format format args) messages)))
               ((symbol-function 'earwig-pincer--start) (lambda () (cl-incf started))))
       (earwig-pincer-stop)
       (should-not (process-live-p earwig-pincer--process))
       (should-not earwig-listen-mode)
       ;; Only the stop says so, not the sentinel, as when Pincer fails
       (should (equal (cl-remove-if-not (lambda (m) (string-match-p "Pincer stopped" m)) messages)
                      (list (concat "Pincer stopped, so Earwig can't record: "
                                    (earwig-pincer--stopped-hint)))))
       (should (string-match-p ".auto. or .sox." (earwig-pincer--stopped-hint)))
       ;; It stays stopped, even as the recorder
       (earwig-pincer-update)
       (should (= started 0))
       (should (string-match-p "\\`Pincer is stopped: "
                               (cadr (should-error (earwig-pincer-ensure) :type 'user-error))))
       ;; Listen mode starts it again
       (earwig-listen-mode 1)
       (should-not earwig-pincer--stopped)
       (should (= started 1))))))

(ert-deftest earwig-test-pincer-start-after-stop ()
  "Pincer started again after a stop runs `earwig-pincer-command' as it is then."
  (let ((earwig-mode t)
        (earwig-listen-mode nil)
        (earwig-recorder 'pincer)
        (earwig-pincer-command '("earwig-pincer" "--model" "old"))
        (earwig-input-device nil)
        (earwig-pincer--process nil)
        (earwig-pincer--stopped nil)
        (command nil))
    (earwig-test-logging
     (cl-letf (((symbol-function 'make-process)
                (lambda (&rest args) (setq command (plist-get args :command)) nil))
               ((symbol-function 'message) #'ignore))
       (earwig-pincer-stop)
       (setq earwig-pincer-command '("earwig-pincer" "--model" "new"))
       (earwig-pincer-start)
       (should-not earwig-pincer--stopped)
       (should (equal command '("earwig-pincer" "--model" "new" "--device" "default")))))))

(defun earwig-test-pincer-program ()
  "Return the Pincer program the tests use, or nil.
The environment variable EARWIG_PINCER names it; otherwise it's
earwig-pincer on the path."
  (let ((program (or (getenv "EARWIG_PINCER") (executable-find "earwig-pincer"))))
    (and program (file-executable-p program) program)))

(ert-deftest earwig-test-listen-command ()
  "A command said after the wake word runs, without a key."
  (skip-unless (and (executable-find "sox") (executable-find "say")
                    (earwig-server-ready-p) (earwig-test-pincer-program)))
  (let* ((pincer (earwig-test-pincer-program))
         (dir (make-temp-file "earwig-test-" t))
         (aiff (expand-file-name "speech.aiff" dir))
         (wav (expand-file-name "speech.wav" dir))
         (earwig-pincer-command (list pincer "--input" wav "--realtime"))
         (earwig-wake-words '("hey jarvis"))
         (earwig-command-pause 0.8)
         (earwig-command-preview t)
         (earwig-input-device "default")
         (inhibit-message t)
         (events nil)
         (record (lambda (event) (push (alist-get 'event event) events))))
    (advice-add 'earwig-pincer--event :before record)
    (unwind-protect
        (progn
          (call-process "say" nil nil nil "-v" "Samantha" "-o" aiff
                        "This is a sentence before. [[slnc 600]] Hey Jarvis, delete last word. [[slnc 5000]]")
          (call-process "sox" nil nil nil aiff "-r" "16000" "-c" "1" "-b" "16" wav)
          (with-temp-buffer
            (set-window-buffer nil (current-buffer))
            (insert "One two three")
            (earwig-listen-mode 1)
            (with-timeout (30 (error "The command didn't run"))
              (while (or (equal (buffer-string) "One two three")
                         (not (member "end" events)))
                ;; Batch Emacs on macOS can fail its select() as a
                ;; subprocess exits; the processes carry on regardless
                (condition-case err
                    (sleep-for 0.1)
                  (file-error
                   (unless (equal (cadr err) "Failed select")
                     (signal (car err) (cdr err)))))))
            (should (equal (buffer-string) "One two"))
            ;; Stopped at the pause, before the file ran out
            (should (member "end" events))
            (should (member "stopped" (member "end" events)))))
      (advice-remove 'earwig-pincer--event record)
      (earwig-listen-mode -1)
      (earwig-mode -1)
      (delete-directory dir t))))

(ert-deftest earwig-test-listen-goes-with-earwig-mode ()
  "Pincer runs only while `earwig-mode' is on, which listen mode goes with."
  (skip-unless (and (executable-find "sox") (earwig-test-pincer-program)))
  (let* ((dir (make-temp-file "earwig-test-" t))
         (wav (expand-file-name "silence.wav" dir))
         (earwig-pincer-command (list (earwig-test-pincer-program) "--input" wav "--realtime"))
         (earwig-input-device "default")
         (earwig-speech-server-autostart nil)
         (earwig-recorder 'sox)
         (inhibit-message t)
         (exited (lambda ()
                   (earwig-test-wait 10 "Pincer didn't exit"
                                     (lambda () (not (process-live-p earwig-pincer--process)))))))
    (unwind-protect
        (progn
          (call-process "sox" nil nil nil "-n" "-r" "16000" "-c" "1" "-b" "16" wav "trim" "0" "60")
          (earwig-mode -1)
          ;; Listen mode brings earwig-mode, and turning that off ends both
          (earwig-listen-mode 1)
          (should earwig-mode)
          (should (process-live-p earwig-pincer--process))
          (earwig-mode -1)
          (should-not earwig-listen-mode)
          (funcall exited)
          ;; As the recorder, Pincer outlives listen mode, but not earwig-mode
          (let ((earwig-recorder 'pincer))
            (earwig-mode 1)
            (earwig-listen-mode 1)
            (earwig-listen-mode -1)
            (sleep-for 0.5)
            (should (process-live-p earwig-pincer--process))
            (earwig-mode -1)
            (funcall exited)))
      (earwig-listen-mode -1)
      (earwig-mode -1)
      (delete-directory dir t))))

(defmacro earwig-test-with-pincer-recording (text &rest body)
  "Run BODY with the `pincer' recorder reading speech of TEXT made by say.
In a buffer shown in the selected window.  Skipped without say, sox,
the speech server or Pincer."
  (declare (indent 1))
  `(progn
     (skip-unless (and (executable-find "sox") (executable-find "say")
                       (earwig-server-ready-p) (earwig-test-pincer-program)))
     (let* ((dir (make-temp-file "earwig-test-" t))
            (aiff (expand-file-name "speech.aiff" dir))
            (wav (expand-file-name "speech.wav" dir))
            (earwig-recorder 'pincer)
            (earwig-pincer-command (list (earwig-test-pincer-program) "--input" wav "--realtime"))
            (earwig-pincer-key-pre-roll 0.25)
            (earwig-input-device "default")
            (earwig-listen-mode nil)
            (inhibit-message t))
       (unwind-protect
           (progn
             (call-process "say" nil nil nil "-v" "Samantha" "-o" aiff ,text)
             (call-process "sox" nil nil nil aiff "-r" "16000" "-c" "1" "-b" "16" wav)
             (with-temp-buffer
               (set-window-buffer nil (current-buffer))
               ,@body))
         (earwig-pincer--quit)
         (with-timeout (5) (while (process-live-p earwig-pincer--process) (sleep-for 0.1)))
         (delete-directory dir t)))))

(defun earwig-test-wait (seconds what condition)
  "Wait up to SECONDS for CONDITION, a function, to hold; fail saying WHAT if not."
  (with-timeout (seconds (error "%s" what))
    (while (not (funcall condition))
      ;; Batch Emacs on macOS can fail its select() as a subprocess
      ;; exits; the processes carry on regardless
      (condition-case err
          (sleep-for 0.1)
        (file-error
         (unless (equal (cadr err) "Failed select")
           (signal (car err) (cdr err))))))))

(ert-deftest earwig-test-pincer-recorder-stream ()
  "The `pincer' recorder streams dictation, as sox does."
  (earwig-test-with-pincer-recording
      "[[slnc 1000]] Hello world, this is a test. [[slnc 2500]] And this is the second part. [[slnc 500]]"
    (let ((earwig-streaming t)
          (earwig--mode 'dictate))
      (should (earwig--stream-p 'dictate))
      (earwig--toggle-recording 'dictate)
      (should (earwig-stream-recording-p))
      (should earwig--audio-flowing)
      ;; Pincer exits at the end of the file, which stops the recording
      (earwig-test-wait 60 "Streaming didn't finish" (lambda () (not earwig--stream-dir)))
      (should (> earwig--stream-count 1))
      (should (string-match-p "\\`Hello world[,.] this is a test\\. And this is the second part\\.\\'"
                              (buffer-string))))))

(ert-deftest earwig-test-pincer-recorder-command ()
  "The `pincer' recorder records a command started with a key."
  (earwig-test-with-pincer-recording "[[slnc 1000]] Go to top. [[slnc 5000]]"
    (let ((earwig-command-pause 0.8)
          (earwig-command-preview t))
      (insert "One\nTwo")
      (earwig--toggle-recording 'command)
      (should (process-live-p earwig--record-process))
      (should (process-get earwig--record-process 'earwig-stop))
      (earwig-test-wait 30 "The command didn't run" (lambda () (= (point) 1)))
      ;; Stopped at the pause, not when the file ran out
      (should (process-live-p earwig-pincer--process)))))

(ert-deftest earwig-test-listen-while-dictating ()
  "Pincer's wake word gives a command while dictating, said without a pause."
  (earwig-test-with-pincer-recording
      "[[slnc 1000]] This is the first sentence. Hey Jarvis, go to top. [[slnc 2500]] Before that. [[slnc 2500]]"
    (let* ((earwig-streaming t)
           (earwig-listen-mode t)
           (earwig-wake-words '("hey jarvis"))
           (earwig--mode 'dictate)
           (woken nil)
           (record (lambda (pos &optional _speech) (push pos woken))))
      (advice-add 'earwig-stream-wake :before record)
      (unwind-protect
          (progn
            (earwig--toggle-recording 'dictate)
            (earwig-test-wait 60 "Streaming didn't finish" (lambda () (not earwig--stream-dir)))
            (should (= (length woken) 1))
            (should (string-match-p
                     "\\`Before that\\. *This is the first sentence\\.\\'" (buffer-string))))
        (advice-remove 'earwig-stream-wake record)))))

(defvar evil-local-mode)
(defvar evil-move-cursor-back)
(defvar evil-state)

(ert-deftest earwig-test-evil-stepped-back ()
  "Leaving evil's insert state moves point back, but not the dictation."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "One.")
    (let ((marker (copy-marker (point-max)))
          (evil-local-mode t)
          (evil-move-cursor-back t)
          (evil-state 'normal))
      (backward-char)
      (should-not (earwig--follow-point marker))
      (should (= marker (point-max)))
      ;; Point goes along onto the last character dictated
      (earwig--insert-text " Two." marker)
      (should (equal (buffer-string) "One. Two."))
      (should (= (point) (1- (point-max))))
      ;; A move of more than that is one
      (goto-char 2)
      (should (earwig--follow-point marker))
      (should (= marker 2)))))

(ert-deftest earwig-test-stream-flush ()
  "A key pressed while provisional text shows puts it in, then does its thing."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (let ((earwig-stream-provisional t)
          (type (lambda (char)
                  (let ((this-command 'self-insert-command)
                        (last-input-event char)
                        (last-command-event char))
                    (run-hooks 'pre-command-hook)
                    (self-insert-command 1 char)))))
      (earwig-test-streaming
       (add-hook 'pre-command-hook #'earwig--stream-flush-on-key nil t)
       ;; The segment being spoken starts anew where its provisional text ends
       (setq earwig--stream-speech t
             earwig--stream-read 48000)
       ;; Punctuation typed replaces the period it ends with
       (earwig--stream-show-provisional "Hello there." 0 32000)
       (funcall type ?!)
       (should (equal (buffer-string) "Hello there!"))
       (should (equal (nth 2 earwig--last-dictation) "Hello there"))
       (should (= earwig--stream-segment-start 32000))
       (should-not earwig--stream-provisional-for)
       (should-not (overlay-get earwig--stream-overlay 'before-string))
       ;; A queued segment is dropped
       (let ((file (expand-file-name "segment.wav" earwig--stream-dir)))
         (write-region "" nil file nil 'silent)
         (setq earwig--stream-queue (list (cons file 32000))
               earwig--stream-segment-start 64000)
         (earwig--stream-show-provisional "Second" 32000 60000)
         (funcall type ?,)
         (should (equal (buffer-string) "Hello there! Second,"))
         (should-not earwig--stream-queue)
         (should-not (file-exists-p file)))
       ;; One in flight has its final text dropped when it comes
       (earwig--stream-show-provisional "Third" 64000 70000)
       (setq earwig--stream-segment-start 80000)
       (funcall type ?.)
       (earwig--stream-transcribed t "Third one." 64000)
       (should (equal (buffer-string) "Hello there! Second, third."))
       (should-not earwig--stream-flushed)
       ;; Not for a mouse event, a voice key or dictation pushed to talk
       (earwig--stream-show-provisional "Fourth" 80000 90000)
       (let ((last-input-event '(mouse-1)))
         (run-hooks 'pre-command-hook))
       (let ((this-command 'earwig-voice-key))
         (run-hooks 'pre-command-hook))
       (let ((earwig--stream-pushed-to-talk t))
         (funcall type ?x))
       (should (equal (buffer-string) "Hello there! Second, third.x"))
       (should (eql earwig--stream-provisional-for 80000))
       ;; The space bar as a push-to-talk key types the space after it
       (let ((earwig-push-to-talk t)
             (earwig-push-to-talk-keys '(("SPC" . dictate)))
             (last-input-event ?\s))
         (earwig-test-presses
           (setq recording 'dictate)
           (earwig-test-press "SPC" 0)))
       (should (equal (buffer-string) "Hello there! Second, third.x fourth "))))))

(ert-deftest earwig-test-punctuation-typed ()
  "Punctuation typed right after a dictation replaces its period or comma."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (add-hook 'post-self-insert-hook #'earwig--punctuation-typed nil t)
    (let ((earwig--last-dictation nil)
          (type (lambda (char)
                  (let ((last-command-event char))
                    (self-insert-command 1 char)))))
      (earwig--insert-text "Is it ready." (point-marker))
      (funcall type ??)
      (should (equal (buffer-string) "Is it ready?"))
      (should (equal (nth 2 earwig--last-dictation) "Is it ready"))
      ;; Typing more goes after it
      (funcall type ?!)
      (should (equal (buffer-string) "Is it ready?!"))
      ;; Not after an edit, nor away from its end, nor for other keys
      (earwig--insert-text " Yes." (point-marker))
      (funcall type ?a)
      (funcall type ?,)
      (should (equal (buffer-string) "Is it ready?! Yes.a,"))
      (earwig--insert-text " No." (point-marker))
      (goto-char 1)
      (funcall type ?,)
      (should (equal (buffer-string) ",Is it ready?! Yes.a, No.")))))

(ert-deftest earwig-test-stream-command ()
  "A command given while dictating ends the dictation so far."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           ran)
       (cl-letf (((symbol-function 'run-at-time)
                  (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
         (earwig--stream-insert "One two." 0)
         (earwig--stream-insert "Zelda, delete last word." 100))
       (should (equal (buffer-string) "One two."))
       (apply ran)
       (should (equal (buffer-string) "One."))
       (earwig--stream-insert "Three." 200)
       (should (equal (buffer-string) "One. Three."))
       (should (equal (nth 2 earwig--last-dictation) " Three."))))))

(defmacro earwig-test-stream-audio (&rest body)
  "Run BODY streaming, with `earwig-test-say' appending audio and measuring it.
Segments sent to the server are recorded in `earwig-test-sent' instead,
and functions run later in `earwig-test-later'."
  (declare (indent 0))
  `(earwig-test-streaming
    (let ((earwig-stream-provisional t)
          (earwig-stream-speech-onset 0.03)
          (earwig-stream-noise-floor 10)
          (earwig-stream-speech-ratio 3.0)
          (earwig-stream-max-segment nil)
          (earwig-wake-word-commands t)
          (earwig-test-sent nil)
          (earwig-test-later nil))
      (cl-letf (((symbol-function 'earwig--stream-request)
                 (lambda (file _callback &optional _label)
                   (unless (equal (file-name-nondirectory file) "provisional.wav")
                     (push file earwig-test-sent))))
                ((symbol-function 'run-at-time)
                 (lambda (_time _repeat function &rest args)
                   (push (cons function args) earwig-test-later))))
        ,@body))))

(defvar earwig-test-sent nil "Files sent to the server, in `earwig-test-stream-audio'.")
(defvar earwig-test-later nil "Functions run later, in `earwig-test-stream-audio'.")

(defun earwig-test-say (&rest runs)
  "Append RUNS of frames, as for `earwig-test-frames', and measure them."
  (let ((coding-system-for-write 'no-conversion))
    (write-region (apply #'earwig-test-frames runs) nil (earwig--stream-raw) t 'silent))
  (earwig--stream-measure))

(defun earwig-test-run-later ()
  "Run the functions `earwig-test-later' holds, oldest first."
  (let ((later (reverse earwig-test-later)))
    (setq earwig-test-later nil)
    (dolist (call later)
      (apply call))))

(ert-deftest earwig-test-stream-silence-stop ()
  "Dictation goes on while you talk, and stops once nothing is said for a while."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (let ((earwig-dictation-silence-timeout 3)
            (earwig-dictation-pause 0.6)
            (earwig--stream-silence-stopped nil)
            (earwig--stream-process (make-process :name "earwig-test-recorder" :command '("cat")
                                                  :connection-type 'pipe :noquery t))
            (stops 0)
            (inhibit-message t))
        (unwind-protect
            (cl-letf (((symbol-function 'earwig--stop-recorder) (lambda (_) (cl-incf stops))))
              ;; Talking on and off, for longer than the timeout
              (dotimes (_ 3)
                (earwig-test-say '(20 . 20) '(40 . 3000) '(60 . 20)))
              (should (= stops 0))
              ;; Then quiet: 3 s after the last speech, it stops, once
              (earwig-test-say '(30 . 20))
              (should (= stops 0))
              (earwig-test-say '(10 . 20))
              (should (= stops 1))
              (earwig-test-say '(40 . 20))
              (should (= stops 1))
              ;; Not while pushed to talk, nor with the option off
              (setq earwig--stream-silence-stopped nil)
              (let ((earwig--stream-pushed-to-talk t))
                (earwig-test-say '(40 . 20)))
              (let ((earwig-dictation-silence-timeout nil))
                (earwig-test-say '(40 . 20)))
              (should (= stops 1)))
          (delete-process earwig--stream-process))))))

(ert-deftest earwig-test-pincer-record-timeout ()
  "A recording through Pincer stops by itself only when given a timeout."
  (let ((timers nil)
        (earwig-pincer--timeout nil)
        (earwig-pincer--recording nil))
    (cl-letf (((symbol-function 'earwig-pincer-ensure) #'ignore)
              ((symbol-function 'earwig-pincer--send) #'ignore)
              ((symbol-function 'run-at-time)
               (lambda (time &rest _) (push time timers) 'timer)))
      (dolist (timeout '(nil 300))
        (let ((proc (earwig-pincer-record "/tmp/earwig-test.raw" 'raw #'ignore nil timeout)))
          (delete-process proc)))
      (should (equal timers '(300))))))

(ert-deftest earwig-test-stream-command-ends-at-pause ()
  "A command found by its wake word ends at the command pause once complete."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "One two three")
    (earwig-test-stream-audio
      (let ((earwig-command-pause 0.6)
            (earwig-dictation-pause 1.5)
            (earwig-wake-word-commands-end-at-pause t))
        (earwig-test-say '(20 . 20) '(30 . 3000))
        ;; Its provisional text, of all the speech
        (earwig--stream-show-provisional "Zelda, delete last word." 0 earwig--stream-read)
        (should (eq earwig--command-heard t))
        (earwig-test-say '(25 . 20))
        ;; Cut after 0.6 s, in the middle of the pause, and run as heard,
        ;; not sent to the server
        (should (= earwig--stream-segment-start (* 60 960)))
        (should-not earwig-test-sent)
        (earwig-test-run-later)
        (should (equal (buffer-string) "One two"))
        ;; Not while it isn't complete: it ends as dictation then
        (setq earwig--stream-segment-start earwig--stream-read)
        (earwig-test-say '(30 . 3000))
        (earwig--stream-show-provisional "Zelda, go to line" earwig--stream-segment-start
                                         earwig--stream-read)
        (let ((start earwig--stream-segment-start))
          (earwig-test-say '(25 . 20))
          (should (= earwig--stream-segment-start start))
          (earwig-test-say '(30 . 20))
          (should (> earwig--stream-segment-start start)))
        (should (= (length earwig-test-sent) 1))
        ;; Nor with the setting off
        (let ((earwig-wake-word-commands-end-at-pause nil))
          (setq earwig--stream-segment-start earwig--stream-read
                earwig-test-sent nil)
          (earwig-test-say '(30 . 3000))
          (earwig--stream-show-provisional "Zelda, go to top." earwig--stream-segment-start
                                           earwig--stream-read)
          (let ((start earwig--stream-segment-start))
            (earwig-test-say '(25 . 20))
            (should (= earwig--stream-segment-start start))))))))

(ert-deftest earwig-test-stream-wake ()
  "Pincer's wake word cuts the dictation at the pause before it."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (let ((earwig-command-pause 0.6)
            (earwig-unfinished-command-pause 2.0)
            (earwig-dictation-pause 0.6)
            (earwig-wake-word-keeps-provisional-text t)
            (earwig-provisional-command-display 'buffer)
            (earwig-wake-words '("hey jarvis")))
        ;; Dictation, a pause of 0.3 s, and the wake word: heard at frame 95
        (earwig-test-say '(20 . 20) '(40 . 3000))
        (earwig--stream-show-provisional "This is it." 0 earwig--stream-read)
        (earwig-test-say '(10 . 30) '(25 . 3000))
        ;; The pause was too short to cut it
        (should (= earwig--stream-segment-start 0))
        (earwig-stream-wake (* 95 960))
        ;; Cut in the middle of the pause
        (should (= earwig--stream-segment-start 62400))
        (should (equal earwig--stream-commands '((62400 . command))))
        ;; The dictation before went in as shown
        (should-not earwig-test-sent)
        (should (equal (buffer-string) "This is it."))
        (should (eq earwig--command-heard t))
        ;; The command, with what's said after it, isn't ended by the
        ;; dictation pause
        (earwig-test-say '(10 . 3000) '(15 . 20))
        (should (= earwig--stream-segment-start 62400))
        (earwig--stream-show-provisional "Hey Jarvis, go to top." earwig--stream-segment-start
                                         earwig--stream-read)
        (should (equal (substring-no-properties
                        (overlay-get earwig--stream-overlay 'before-string))
                       " ▶ go to top"))
        (earwig-test-say '(10 . 20))
        (should (> earwig--stream-segment-start 62400))
        (should-not earwig--stream-commands)
        (should-not earwig-test-sent)
        (earwig-test-run-later)
        (should (= (point) 1))
        ;; After it, dictation again
        (should-not (earwig--stream-command-segment-p))))))

(ert-deftest earwig-test-stream-wake-no-pause ()
  "Said without a pause, the wake word makes the whole segment the command.
Its text is split at the wake word, rather than its audio in the
middle of speech."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (let ((earwig-command-pause 0.6)
            (earwig-wake-words '("hey jarvis"))
            (earwig-provisional-command-display 'buffer)
            (earwig-recording-icon "D")
            (earwig-command-icon "C"))
        (earwig-test-say '(20 . 20) '(40 . 3000) '(3 . 30) '(25 . 3000))
        (earwig--stream-show-provisional "This is it" 0 (* 60 960))
        (earwig-stream-wake (* 88 960))
        (should (= earwig--stream-segment-start 0))
        (should (equal earwig--stream-commands '((0 . command))))
        ;; Its dictation still shows, the command's mark after it
        (should (equal (substring-no-properties
                        (overlay-get earwig--stream-overlay 'before-string))
                       "D This is it C"))
        (earwig-test-say '(10 . 3000))
        (earwig--stream-show-provisional "This is it, hey Jarvis, go to top." 0
                                         earwig--stream-read)
        (should (equal (substring-no-properties
                        (overlay-get earwig--stream-overlay 'before-string))
                       "D This is it. C go to top"))
        (earwig-test-say '(25 . 20))
        (should-not earwig-test-sent)
        (should (equal (buffer-string) "This is it."))
        (earwig-test-run-later)
        (should (= (point) 1))))))

(ert-deftest earwig-test-stream-wake-transcribed-again ()
  "The dictation before the wake word is transcribed if its text lags."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (let ((earwig-wake-word-keeps-provisional-text t)
            (earwig-unfinished-command-pause 1.0))
        (earwig-test-say '(20 . 20) '(40 . 3000))
        ;; Provisional text of only part of the speech
        (earwig--stream-show-provisional "This is" 0 (* 40 960))
        (earwig-test-say '(10 . 30) '(25 . 3000))
        (earwig-stream-wake (* 95 960))
        (should (= (length earwig-test-sent) 1))
        (should (equal (buffer-string) ""))
        ;; Nor with the setting off, however much it covers
        (let ((earwig-wake-word-keeps-provisional-text nil)
              (earwig-test-sent nil))
          (setq earwig--stream-commands nil)
          (earwig-test-say '(40 . 20) '(40 . 3000))
          (earwig--stream-show-provisional "More." earwig--stream-segment-start
                                           earwig--stream-read)
          (earwig-test-say '(10 . 30) '(25 . 3000))
          (earwig-stream-wake earwig--stream-read)
          (should (= (length earwig-test-sent) 1))
          (should (equal (buffer-string) "")))))))

(ert-deftest earwig-test-stream-wake-cut ()
  "The cut for the wake word is at a pause before it, or the segment's start."
  (earwig-test-streaming
   (let ((earwig-stream-noise-floor 10)
         (earwig-stream-speech-ratio 3.0)
         (pos (* 100 960)))
     (cl-flet ((levels (&rest runs)
                 ;; Newest first, as (FRAMES . LEVEL)
                 (setq earwig--stream-levels
                       (apply #'append (mapcar (lambda (run) (make-list (car run) (cdr run)))
                                               runs)))))
       (setq earwig--stream-read pos
             earwig--stream-segment-start 0)
       ;; In the middle of a pause of 0.3 s; the oldest frames are quiet,
       ;; for the noise level
       (levels '(30 . 3000) '(10 . 20) '(40 . 3000) '(20 . 20))
       (should (= (earwig--stream-wake-cut pos) 62400))
       ;; Not one of 0.15 s, the segment's start then
       (levels '(30 . 3000) '(5 . 20) '(45 . 3000) '(20 . 20))
       (should (= (earwig--stream-wake-cut pos) 0))
       ;; Nor one where the wake word may be
       (levels '(5 . 3000) '(10 . 20) '(65 . 3000) '(20 . 20))
       (should (= (earwig--stream-wake-cut pos) 0))
       ;; Quiet back to the segment's start: nothing said before
       (levels '(60 . 3000) '(40 . 20))
       (should (= (earwig--stream-wake-cut pos) 0))
       (setq earwig--stream-segment-start (* 30 960))
       (should (= (earwig--stream-wake-cut pos) (* 30 960)))))))

(ert-deftest earwig-test-stream-woken-split ()
  "The command after Pincer's wake word, however the wake word was transcribed."
  (let ((earwig-wake-words '("zelda")))
    (dolist (case '(("This is a test, Zelda. Delete last word." "This is a test." . "Delete last word.")
                    ;; Heard as something else that sounds like it
                    ("This is a test cell to delete last word." "This is a test" . "delete last word.")
                    ("Sell the go to top." "" . "go to top.")
                    ("Selda, go to top, never mind." "" . "go to top, never mind.")
                    ;; Not like it: it stays with the dictation
                    ("This is a test louder go to top." "This is a test louder" . "go to top.")))
      (should (equal (earwig--stream-woken-split (car case)) (cdr case))))
    (should-not (earwig--stream-woken-split "Banana split."))
    (should (equal (earwig--sound-key "Zelda") "slt"))
    (should (equal (earwig--sound-key "sell the") "slt")))
  (should (equal (let ((earwig-wake-words '("hey jarvis")))
                   (earwig--split-at-wake-words "go to line hey jarvis go to top, hey Jarvis"))
                 '("go to line" "go to top,"))))

(ert-deftest earwig-test-stream-woken-transcribed ()
  "What's before Pincer's wake word is dictation; the rest must be a command."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "Start.")
    (earwig-test-stream-audio
      (let ((earwig-wake-words '("hey jarvis"))
            messages)
        (cl-letf (((symbol-function 'message)
                   (lambda (format &rest args)
                     (when format (push (apply #'format format args) messages)))))
          (setq earwig--stream-commands '((0 . command) (100 . command) (200 . if-complete)
                                          (300 . drop) (400 . command) (500 . command))
                earwig--stream-segment-start 600)
          (earwig--stream-transcribed t "So that's it, hey Jarvis, go to top." 0)
          (should (equal (buffer-string) "Start. So that's it."))
          (earwig-test-run-later)
          (should (= (point) 1))
          ;; Not a command: it says so, rather than going in
          (earwig--stream-transcribed t "Hey Jarvis, banana." 100)
          ;; Said again before it was complete
          (earwig--stream-transcribed t "Hey Jarvis, go to line" 200)
          (earwig--stream-transcribed t "Hey Jarvis, go to top" 300)
          ;; The wake word not transcribed as such, nor a command after it
          (earwig--stream-transcribed t "Hey Travis." 400)
          (should (equal (buffer-string) "Start. So that's it."))
          (should-not earwig-test-later)
          ;; Said again in the same segment
          (goto-char (point-max))
          (earwig--stream-transcribed t "Hey Jarvis, go to line, hey Jarvis, go to top." 500)
          (earwig-test-run-later)
          (should (= (point) 1))
          (should-not earwig--stream-commands)
          (should (equal (reverse (remove "Mark set" messages))
                         '("No voice command for \"banana\""
                           "Voice command dropped, not complete: go to line"
                           "Voice command dropped: go to top"
                           "No voice command for \"Hey Travis\""
                           "Voice command dropped, not complete: go to line"))))))))

(ert-deftest earwig-test-stream-wake-again ()
  "The wake word said again during a command starts the next one."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (let ((earwig-wake-words '("hey jarvis"))
            (earwig-unfinished-command-pause 3.0))
        (earwig-test-say '(20 . 20) '(30 . 3000))
        ;; Nothing said before it: the whole segment is the command
        (earwig-stream-wake (* 50 960))
        (should (equal earwig--stream-commands '((0 . command))))
        (should-not earwig--stream-queue)
        ;; Said again after a pause: cut there
        (earwig-test-say '(10 . 30) '(40 . 3000))
        (dolist (case '((next-command . if-complete) (start-over . drop)))
          (let ((earwig-repeated-wake-word (car case))
                (earwig--stream-commands '((0 . command)))
                (earwig--stream-segment-start 0)
                (earwig-test-sent nil))
            (earwig-stream-wake (* 100 960))
            (should (equal earwig--stream-commands `((52800 . command) (0 . ,(cdr case)))))
            ;; Sent for its final text, as its provisional text has none
            (should (= (length earwig-test-sent) 1))))
        ;; Without a pause, it stays one, split by its text
        (let ((earwig--stream-commands '((52800 . command)))
              (earwig--stream-segment-start 52800)
              (earwig-test-sent nil))
          (earwig-test-say '(3 . 30) '(40 . 3000))
          (earwig-stream-wake earwig--stream-read)
          (should (equal earwig--stream-commands '((52800 . command))))
          (should-not earwig-test-sent))))))

(ert-deftest earwig-test-log-stream ()
  "The log says where dictation was cut and why, and what the wake word did."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-logging
     (earwig-test-stream-audio
       (let ((earwig-dictation-pause 0.6)
             (earwig-wake-words '("zelda")))
         (earwig-test-say '(20 . 20) '(30 . 3000) '(25 . 20))
         (earwig-test-say '(30 . 3000) '(3 . 30) '(20 . 3000))
         (earwig-stream-wake earwig--stream-read)
         (cl-letf (((symbol-function 'message) #'ignore))
           (earwig--stream-transcribed t "Some more cell to go to top." earwig--stream-segment-start))
         (should (equal (earwig-test-log-lines "segment")
                        '("cut [0.00s–1.80s] at a pause, noise 20")))
         (should (string-match-p "\\`@3\\.84s, the segment being spoken from @1\\.80s, measured to @3\\.84s: no pause before it, the whole segment is the command\\'"
                                 (car (earwig-test-log-lines "wake"))))
         (should (equal (earwig-test-log-lines "split")
                        '("no wake word heard: at the commands it ends with, dropping \"cell to\", which sounds like it; dictation \"Some more\", commands (\"go to top.\")"))))))))

(ert-deftest earwig-test-stream-command-moves ()
  "What's said after a command goes where it left point, even while it ran."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "First.")
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           ran)
       (cl-letf (((symbol-function 'run-at-time)
                  (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
         (earwig--stream-insert "Two." 0)
         (earwig--stream-insert "Zelda, go to top." 100))
       ;; The next sentence is being said as the command runs
       (setq earwig--stream-segment-start 200
             earwig--stream-speech t)
       (apply ran)
       (should (= (point) 1))
       (earwig--stream-follow-point)
       (earwig--stream-insert "Zero." 200)
       (should (equal (buffer-string) "Zero. First. Two."))))))

(ert-deftest earwig-test-stream-scratch-segment ()
  "\"scratch that\" takes back only what was said since the last pause."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (buffer-enable-undo)
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (inhibit-message t)
           ran)
       (cl-letf (((symbol-function 'run-at-time)
                  (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
         (earwig--stream-insert "We leave on Friday." 0)
         (earwig--stream-insert "Maybe Saturday." 100)
         (should (equal (buffer-string) "We leave on Friday. Maybe Saturday."))
         (earwig--stream-insert "Zelda, scratch that." 200)
         (apply ran)
         (should (equal (buffer-string) "We leave on Friday."))
         ;; Dictation goes on after what's left
         (earwig--stream-insert "Maybe Sunday." 300)
         (should (equal (buffer-string) "We leave on Friday. Maybe Sunday.")))))))

(ert-deftest earwig-test-stream-command-markup ()
  "\"scratch that\" after a command that added markup leaves the markup."
  (with-temp-buffer
    (org-mode)
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (inhibit-message t)
           ran)
       (cl-letf (((symbol-function 'run-at-time)
                  (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
         (earwig--stream-insert "That's the plan for today." 0)
         (earwig--stream-insert "Zelda, select last sentence and then format bold." 100)
         (apply ran)
         (should (equal (buffer-string) "*That's the plan for today.*"))
         (earwig--stream-insert "Next, the budget needs work." 200)
         (should (equal (buffer-string) "*That's the plan for today.* Next, the budget needs work."))
         (earwig--stream-insert "Zelda, scratch that." 300)
         (apply ran)
         (should (equal (buffer-string) "*That's the plan for today.*")))))))

(ert-deftest earwig-test-stream-provisional-refit ()
  "Provisional text is fitted again when final text goes in before it."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (earwig-provisional-command-display 'buffer))
       ;; The segment at 0 is still being transcribed as the next one shows
       (setq earwig--stream-segment-start 100)
       (earwig--stream-show-provisional "Zelda." 100 200)
       (should (equal (overlay-get earwig--stream-overlay 'before-string) "\u25b6"))
       (earwig--stream-insert "That's the plan for today." 0)
       (should (equal (buffer-string) "That's the plan for today."))
       (should (equal (overlay-get earwig--stream-overlay 'before-string) " \u25b6"))))))

(ert-deftest earwig-test-stream-command-heard ()
  "The mode line shows CMD while a command given while dictating shows, then REC."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (earwig--phase 'recording)
           (earwig--mode 'dictate)
           (saved nil)
           ran)
       (setq earwig--audio-flowing t
             earwig--stream-segment-start 0)
       (earwig--stream-show-provisional "There we go" 0)
       (should (string-match-p "REC" (earwig--mode-line)))
       (earwig--stream-show-provisional "Zelda, save" 0)
       (should (string-match-p "CMD" (earwig--mode-line)))
       (cl-letf (((symbol-function 'save-buffer) (lambda () (interactive) (setq saved t)))
                 ((symbol-function 'run-at-time)
                  (lambda (_time _repeat function &rest args) (setq ran (cons function args)))))
         (earwig--stream-transcribed t "Zelda, save." 0)
         ;; Still CMD until the command has run, then REC
         (should (string-match-p "CMD" (earwig--mode-line)))
         (apply ran))
       (should saved)
       (should (string-match-p "REC" (earwig--mode-line)))
       ;; And when no command matches after all
       (setq earwig--stream-segment-start 100)
       (earwig--stream-show-provisional "Zelda, banana" 100)
       (should (string-match-p "CMD" (earwig--mode-line)))
       (earwig--stream-transcribed t "Zelda, banana." 100)
       (should (string-match-p "REC" (earwig--mode-line)))))))

(ert-deftest earwig-test-mode-line-listening ()
  "MIC shows in listen mode once Pincer is ready, and the entry stays all along."
  (let ((earwig-listen-mode t)
        (earwig-pincer--ready nil)
        (earwig--phase nil)
        (earwig--mode 'command)
        (earwig--command-heard nil)
        (earwig--audio-flowing nil)
        (global-mode-string nil))
    (earwig--show-phase nil)
    (should (equal global-mode-string (list earwig--mode-line-entry)))
    ;; Not while Pincer starts
    (should-not (earwig--mode-line))
    (setq earwig-pincer--ready t)
    (should (equal (earwig--mode-line) " \u25b7 MIC "))
    (should (eq (get-text-property 1 'face (earwig--mode-line)) 'earwig-mode-line-listening))
    ;; Until audio flows
    (earwig--show-phase 'recording)
    (should (string-match-p "MIC" (earwig--mode-line)))
    (setq earwig--audio-flowing t)
    (should (string-match-p "CMD" (earwig--mode-line)))
    (earwig--show-phase 'transcribing)
    (should (string-match-p "STT" (earwig--mode-line)))
    (earwig--show-phase nil)
    (should (string-match-p "MIC" (earwig--mode-line)))
    (should (equal global-mode-string (list earwig--mode-line-entry)))
    ;; Gone with listen mode
    (setq earwig-listen-mode nil)
    (earwig--update-mode-line)
    (should-not global-mode-string)))

(ert-deftest earwig-test-stream-command-echo-area ()
  "A command given while dictating shows in the echo area by default."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (earwig-command-icon "C")
           (earwig-recording-icon "D"))
       (setq earwig--stream-segment-start 0)
       (cl-letf (((symbol-function 'message) #'ignore))
         (earwig--stream-show-provisional "Zelda, go to top" 0)
         (should-not (and earwig--stream-overlay
                          (overlay-get earwig--stream-overlay 'before-string)))
         (should (equal (substring-no-properties earwig--stream-echo) "C go to top"))
         ;; Dictation still shows in the buffer
         (earwig--stream-show-provisional "There we go" 0)
         (should (equal (substring-no-properties
                         (overlay-get earwig--stream-overlay 'before-string))
                        "D There we go"))
         (should-not earwig--stream-echo))))))

(ert-deftest earwig-test-stream-provisional-marks ()
  "Provisional text has a mark; a command's has none of the wake or chain words."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "Hello.")
    (earwig-test-streaming
     (let ((earwig-wake-word-commands t)
           (earwig-provisional-command-display 'buffer)
           (earwig-recording-icon "D")
           (earwig-command-icon "C")
           (earwig-provisional-chain-mark "->"))
       (setq earwig--stream-segment-start 0)
       (dolist (case '(("There we go." " D There we go.")
                       ("Zelda" " C")
                       ("Zelda, select last sentence and then cu" " C select last sentence -> cu")
                       ("Zelda, select last sentence and then cut that and then go to top."
                        " C select last sentence -> cut that -> go to top")
                       ;; Not before a part that's no command
                       ("Zelda, replace and then with so." " C replace and then with so")))
         (earwig--stream-show-provisional (car case) 0)
         (should (equal (substring-no-properties
                         (overlay-get earwig--stream-overlay 'before-string))
                        (cadr case))))
       ;; The chain mark is the command icon by default
       (let ((earwig-provisional-chain-mark nil))
         (earwig--stream-show-provisional "Zelda, go to top and then save" 0)
         (should (equal (substring-no-properties
                         (overlay-get earwig--stream-overlay 'before-string))
                        " C go to top C save")))
       (let ((earwig-provisional-icons nil))
         (earwig--stream-show-provisional "There we go." 0)
         (should (equal (substring-no-properties
                         (overlay-get earwig--stream-overlay 'before-string))
                        " There we go.")))))))

(ert-deftest earwig-test-record-transcribed ()
  "A whole recording's transcription goes in where point is, for \"scratch that\"."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (insert "First.")
    (let ((earwig--mode 'dictate)
          (earwig--record-target (copy-marker (point)))
          (earwig--record-file nil)
          (earwig--last-dictation nil)
          (earwig--phase 'transcribing)
          (global-mode-string (list earwig--mode-line-entry)))
      (earwig--record-transcribed t "Second sentence.")
      (should (equal (buffer-string) "First. Second sentence."))
      (should (= (point) (point-max)))
      (should (equal (nth 2 earwig--last-dictation) " Second sentence."))
      (should-not earwig--record-target)
      (should-not earwig--phase)
      (should-not global-mode-string))))

(ert-deftest earwig-test-nothing-heard ()
  "An empty transcription, or a failed one, says so and inserts nothing."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (let ((earwig--mode 'dictate)
          (earwig--record-file nil)
          messages)
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args)
                   (when format
                     (push (apply #'format format args) messages)))))
        (let ((earwig--record-target (point-marker)))
          (earwig--record-transcribed t ""))
        (let ((earwig--record-target (point-marker)))
          (earwig--record-transcribed nil "Server error")))
      (should (equal (reverse messages)
                     '("Nothing heard" "Transcription failed: Server error")))
      (should (equal (buffer-string) "")))))

(ert-deftest earwig-test-record-runs-whole ()
  "A whole recording, from a file in place of the microphone, is transcribed."
  (skip-unless (and (executable-find "sox") (executable-find "say")
                    (earwig-server-ready-p)))
  (let* ((dir (make-temp-file "earwig-test-" t))
         (aiff (expand-file-name "speech.aiff" dir))
         (earwig--mode 'dictate)
         (earwig-recorder 'sox)
         (earwig-recording-timeout nil)
         (inhibit-message t))
    (unwind-protect
        (progn
          (call-process "say" nil nil nil "-o" aiff "Hello world, this is a test.")
          (cl-letf (((symbol-function 'earwig--sox-input-args) (lambda () (list aiff))))
            (with-temp-buffer
              (set-window-buffer nil (current-buffer))
              (earwig--record)
              (with-timeout (60 (error "Recording didn't finish"))
                (while earwig--record-file
                  (condition-case err
                      (sleep-for 0.1)
                    (file-error
                     (unless (equal (cadr err) "Failed select")
                       (signal (car err) (cdr err)))))))
              (should (string-match-p "\\`Hello world[,.] this is a test\\.\\'"
                                      (buffer-string))))))
      (delete-directory dir t))))

(ert-deftest earwig-test-check-quiet ()
  "The microphone check warns when it records almost silence."
  (cl-letf (((symbol-function 'earwig--input-devices) #'ignore)
            ((symbol-function 'earwig--check-server) (lambda () '(fail "Server" "down")))
            ((symbol-function 'earwig--check-record) #'ignore))
    (let ((earwig-input-device "Mic"))
      (dolist (case '((0.0004 warn) (0.02 ok) (0.0 fail) (0.00004 fail)))
        (cl-letf (((symbol-function 'earwig--check-level) (lambda (_) (car case))))
          (should (eq (car (car (earwig--check-microphone))) (cadr case))))))))

(ert-deftest earwig-test-recorder-auto ()
  "`auto' records with Pincer when it's found and not stopped, with sox otherwise."
  (let ((earwig-recorder 'auto)
        (earwig-pincer-command '("earwig-pincer"))
        (earwig-pincer--stopped nil)
        (found nil))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (program &rest _) (and found (equal program "earwig-pincer")
                                              "/usr/local/bin/earwig-pincer"))))
      ;; Not installed
      (should (eq (earwig--recorder) 'sox))
      (setq found t)
      (should (eq (earwig--recorder) 'pincer))
      ;; Stopped by hand, or after failing: sox meanwhile
      (setq earwig-pincer--stopped t)
      (should (eq (earwig--recorder) 'sox))
      (setq earwig-pincer--stopped nil)
      ;; Not set
      (let ((earwig-pincer-command nil))
        (should (eq (earwig--recorder) 'sox)))
      ;; Chosen, whatever is installed
      (let ((earwig-recorder 'sox))
        (should (eq (earwig--recorder) 'sox))))
    ;; Given with its directory, as the README installs it
    (let* ((dir (make-temp-file "earwig-test-pincer" t))
           (program (expand-file-name "earwig-pincer" dir)))
      (unwind-protect
          (let ((earwig-pincer-command (list program)))
            (should (eq (earwig--recorder) 'sox))
            (with-temp-file program (insert "#!/bin/sh\n"))
            (set-file-modes program #o755)
            (should (eq (earwig--recorder) 'pincer))
            (should (equal (earwig--pincer-program) program)))
        (delete-directory dir t)))))

(ert-deftest earwig-test-recorder-auto-pincer-fails ()
  "With `auto', Pincer exiting by itself leaves it stopped, and sox records."
  (let ((earwig-mode t)
        (earwig-listen-mode nil)
        (earwig-recorder 'auto)
        (earwig-pincer-command '("earwig-pincer"))
        (earwig-pincer--stopped nil)
        (earwig-pincer--ready nil)
        (earwig-pincer--recording nil)
        (messages nil))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (program &rest _) (and (member program '("earwig-pincer" "sox"))
                                              (concat "/usr/bin/" program))))
              ((symbol-function 'message)
               (lambda (format &rest args) (push (apply #'format format args) messages)))
              ;; Exits at once, as Pincer does when it can't open the microphone
              ((symbol-function 'earwig-pincer--start)
               (lambda ()
                 (setq earwig-pincer--process
                       (make-process :name "earwig-test-pincer" :command '("false")
                                     :connection-type 'pipe :noquery t
                                     :sentinel #'earwig-pincer--sentinel)))))
      (should (eq (earwig--recorder) 'pincer))
      (earwig--recorder-ensure)
      (should earwig-pincer--stopped)
      (should (eq (earwig--recorder) 'sox))
      (should (cl-some (lambda (m) (string-match-p "\\`Pincer stopped, so Earwig records with sox until " m))
                       messages))
      ;; Chosen, it isn't left for sox
      (setq earwig-pincer--stopped nil)
      (let ((earwig-recorder 'pincer))
        (should-error (earwig--recorder-ensure))
        (should-not earwig-pincer--stopped)))))

(ert-deftest earwig-test-recorder-ensure ()
  "Recording says what to install when there's nothing to record with."
  (let ((system-type 'darwin)
        (earwig-pincer-command nil)
        (earwig-pincer--stopped nil))
    (cl-letf (((symbol-function 'executable-find) (lambda (program) (equal program "brew"))))
      (let ((earwig-recorder 'auto))
        (should (string-match-p "\\`Nothing to record with: install Pincer.*brew install sox"
                                (cadr (should-error (earwig--recorder-ensure) :type 'user-error)))))
      (let ((earwig-recorder 'sox))
        (should (string-match-p "\\`sox isn.t installed: brew install sox\\'"
                                (cadr (should-error (earwig--recorder-ensure) :type 'user-error)))))
      ;; A setting from before ffmpeg went
      (let ((earwig-recorder 'ffmpeg))
        (should (string-match-p "can.t be .ffmpeg."
                                (cadr (should-error (earwig--recorder-ensure) :type 'user-error))))))
    (cl-letf (((symbol-function 'executable-find) (lambda (program) (equal program "sox"))))
      (let ((earwig-recorder 'auto))
        (should-not (earwig--recorder-ensure))))))

(ert-deftest earwig-test-check-recorder ()
  "The setup check names the recorder, or what to install."
  (let ((system-type 'darwin)
        (earwig-pincer-command nil)
        (earwig-pincer--stopped nil)
        (earwig-audio-driver 'coreaudio))
    (cl-letf (((symbol-function 'earwig--sox-drivers) (lambda () '(coreaudio))))
      (cl-letf (((symbol-function 'executable-find)
                 (lambda (name &rest _) (and (member name '("brew" "curl")) (concat "/usr/bin/" name)))))
        (let* ((earwig-recorder 'auto)
               (recorder (assoc "Recorder" (mapcar #'cdr (earwig--check-tools)))))
          (should (equal (nth 1 recorder) "neither Pincer nor sox"))
          (should (string-match-p "earwig-pincer-command, or brew install sox" (nth 2 recorder))))
        (let* ((earwig-recorder 'sox)
               (recorder (assoc "Recorder" (mapcar #'cdr (earwig--check-tools)))))
          (should (equal (cdr recorder) '("sox not found" "brew install sox")))))
      (cl-letf (((symbol-function 'executable-find)
                 (lambda (name &rest _) (and (member name '("sox" "curl")) (concat "/usr/bin/" name)))))
        (let ((earwig-recorder 'auto))
          (should (equal (car (earwig--check-tools)) '(ok "Recorder" "sox (/usr/bin/sox)"))))))))

(ert-deftest earwig-test-command-buffer ()
  "A command runs in the buffer it was given for, whatever is current."
  (let ((inhibit-message t))
    (with-temp-buffer
      (set-window-buffer nil (current-buffer))
      (insert "Alpha beta")
      (let ((shown (current-buffer)))
        (with-temp-buffer
          (insert "Other text")
          (earwig--run-command-in "delete last word" shown)
          (should (equal (buffer-string) "Other text")))
        (should (equal (buffer-string) "Alpha"))))))

(ert-deftest earwig-test-stream-in-order ()
  "The next segment is only sent once the last one's text is in.
Not as soon as its request exits, as Emacs may read the output of
several finished requests at once and run their callbacks in any order."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-streaming
     (let (sent)
       (cl-letf (((symbol-function 'earwig-server-transcribe)
                  (lambda (file callback &optional _label)
                    (push (cons file callback) sent)
                    ;; A request that has exited, its callback not run yet
                    (let ((process (make-process :name "earwig-test" :command '("true")
                                                 :sentinel #'ignore :noquery t
                                                 :connection-type 'pipe)))
                      (while (process-live-p process) (accept-process-output process 0.05))
                      process))))
         (dolist (start '(0 32000))
           (let ((file (expand-file-name (format "%d.wav" start) earwig--stream-dir)))
             (with-temp-file file (insert (make-string 8000 ?a)))
             (setq earwig--stream-queue (append earwig--stream-queue (list (cons file start))))))
         (earwig--stream-next)
         (earwig--stream-next)
         (should (= (length sent) 1))
         (funcall (cdr (car sent)) t "First.")
         (should (= (length sent) 2))
         (funcall (cdr (car sent)) t "Second.")
         (should (equal (buffer-string) "First. Second.")))))))

(ert-deftest earwig-test-terminal-spacing ()
  "Dictations typed into a terminal one after another don't run together."
  (with-temp-buffer
    (let ((earwig--terminal-last nil))
      (cl-letf (((symbol-function 'derived-mode-p) (lambda (&rest modes) (memq 'ghostel-mode modes)))
                ;; The terminal echoes what's typed
                ((symbol-function 'ghostel-send-string) #'insert))
        (insert "$ ")
        (earwig--send-to-terminal "Hello there.")
        (earwig--send-to-terminal "And more.")
        (earwig--send-to-terminal ", then this.")
        (should (equal (buffer-string) "$ Hello there. And more., then this."))
        ;; Not after something else was typed
        (insert "x")
        (earwig--send-to-terminal "Next")
        (should (equal (buffer-string) "$ Hello there. And more., then this.xNext"))))))

(ert-deftest earwig-test-provisional-face ()
  (let ((earwig-wake-word-commands t))
    (should (eq (earwig--provisional-face "Hello there") 'earwig-provisional))
    (cl-letf (((symbol-function 'face-foreground)
               (lambda (face &rest _) (and (eq face 'earwig-mode-line-command) "red"))))
      ;; Before anything follows the wake word, too
      (dolist (text '("Zelda" "Zelda, save the file"))
        (should (equal (earwig--provisional-face text)
                       '(earwig-provisional-command (:foreground "red") earwig-provisional))))))
  (let ((earwig-wake-word-commands nil))
    (should (eq (earwig--provisional-face "Zelda, save") 'earwig-provisional))))

(ert-deftest earwig-test-wav-header ()
  (should (= (length (earwig--wav-header 100)) 44)))

(ert-deftest earwig-test-stream ()
  "Stream two sentences with a pause between them, made by say."
  (skip-unless (and (executable-find "sox") (executable-find "say")
                    (earwig-server-ready-p)))
  (let* ((dir (make-temp-file "earwig-test-" t))
         (aiff (expand-file-name "speech.aiff" dir))
         (wav (expand-file-name "speech.wav" dir))
         (earwig--stream-input (list wav))
         (earwig--mode 'dictate)
         (inhibit-message t))
    (unwind-protect
        (progn
          (call-process "say" nil nil nil "-o" aiff
                        "Hello world, this is a test. [[slnc 2500]] And this is the second part.")
          (call-process "sox" nil nil nil aiff "-r" "16000" "-c" "1" "-b" "16" wav)
          (with-temp-buffer
            ;; Dictation goes to the selected window
            (set-window-buffer nil (current-buffer))
            (earwig-stream-start)
            (with-timeout (60 (error "Streaming didn't finish"))
              (while earwig--stream-dir
                ;; Batch Emacs on macOS can fail its select() as a
                ;; subprocess exits; the processes carry on regardless
                (condition-case err
                    (sleep-for 0.1)
                  (file-error
                   (unless (equal (cadr err) "Failed select")
                     (signal (car err) (cdr err)))))))
            (should (> earwig--stream-count 1))
            (should (string-match-p "\\`Hello world[,.] this is a test\\. And this is the second part\\.\\'"
                                    (buffer-string)))))
      (delete-directory dir t))))

;;;; Speech told by Pincer's VAD

(defmacro earwig-test-with-vad (var &rest body)
  "Run BODY with VAR bound to a recording whose speech Pincer's VAD tells."
  (declare (indent 1))
  `(let ((,var (make-pipe-process :name "earwig-test-vad" :noquery t)))
     (process-put ,var 'earwig-vad t)
     (unwind-protect
         (progn ,@body)
       (delete-process ,var))))

(ert-deftest earwig-test-vad-spans ()
  "The speech Pincer's VAD told: where it ends, where it is, and the gaps in it."
  (let ((earwig-vad-min-score 0.5))
    (earwig-test-with-vad proc
      (process-put proc 'earwig-speech '((50000 nil nil) (30000 40000 0.3) (10000 20000 0.9)))
      (should (earwig--vad-p proc))
      (should-not (earwig--vad-p 'sox))
      ;; Not speech scoring less than the least, once it's known
      (let ((spans (earwig--vad-spans proc)))
        (should (equal spans '((50000 nil nil) (10000 20000 0.9))))
        (let ((earwig-vad-min-score nil))
          (should (= (length (earwig--vad-spans proc)) 3)))
        ;; Speech going on ends where it's measured to
        (should (= (earwig--vad-speech-end spans 5000) 0))
        (should (= (earwig--vad-speech-end spans 15000) 15000))
        (should (= (earwig--vad-speech-end spans 45000) 20000))
        (should (= (earwig--vad-speech-end spans 60000) 60000))
        (should (earwig--vad-speech-between spans 19000 25000))
        (should-not (earwig--vad-speech-between spans 20000 50000))
        (should (earwig--vad-speech-between spans 49000 51000))
        ;; The middle of the longest gap, at a sample
        (should (= (earwig--vad-gap spans 0 60000) 35000))
        (should (= (earwig--vad-gap spans 15000 22000) 21000))
        (should-not (earwig--vad-gap spans 12000 19000))
        (should (= (earwig--vad-gap '((1002 2000 nil)) 0 1500) 500))))))

(ert-deftest earwig-test-pincer-vad-events ()
  "Pincer's speech events are noted in its recording, in bytes of it."
  (let ((earwig-pincer--vad nil)
        (earwig-pincer--ready nil)
        (earwig-pincer--recording nil)
        (earwig-pincer--started nil)
        (earwig-pincer--from 0)
        (earwig-pincer--timeout nil)
        (earwig-pincer--pending "")
        (earwig--audio-flowing nil)
        (earwig-listen-mode nil))
    (cl-letf (((symbol-function 'earwig-pincer-ensure) #'ignore)
              ((symbol-function 'earwig-pincer--send) #'ignore))
      (cl-flet ((events (&rest lines)
                  (earwig-pincer--filter nil (concat (string-join lines "\n") "\n"))))
        ;; Without a VAD, as with --no-vad, or from an older Pincer
        (events "{\"event\": \"ready\", \"vad\": null}")
        (should-not earwig-pincer--vad)
        (events "{\"event\": \"ready\"}")
        (should-not earwig-pincer--vad)
        (let ((proc (earwig-pincer-record "/tmp/earwig-test.raw" 'raw #'ignore)))
          (should-not (earwig--vad-p proc))
          (delete-process proc))
        (events "{\"event\": \"ready\", \"vad\": {\"model\": \"silero-v4\", \"threshold\": 0.5}}")
        (should earwig-pincer--vad)
        (let ((proc (earwig-pincer-record "/tmp/earwig-test.raw" 'raw #'ignore)))
          (unwind-protect
              (progn
                (should (earwig--vad-p proc))
                ;; Before it's started, as `started' says what's in it
                (events "{\"event\": \"speech-start\", \"from\": 2500, \"position\": 4500, \"score\": 0.8}")
                (should-not (process-get proc 'earwig-speech))
                (events "{\"event\": \"started\", \"path\": \"/tmp/earwig-test.raw\", \"from\": 3000, \"position\": 9000, \"speech\": [[1000, 2000], [2500, null]]}")
                (should (equal (process-get proc 'earwig-speech)
                               '((-500 nil nil) (-2000 -1000 nil))))
                (events "{\"event\": \"speech-end\", \"from\": 2500, \"to\": 8000, \"position\": 12800, \"peak\": 0.9, \"mean\": 0.7}"
                        "{\"event\": \"speech-start\", \"from\": 20000, \"position\": 24000, \"score\": 0.8}")
                (should (equal (process-get proc 'earwig-speech)
                               '((17000 nil nil) (-500 5000 0.7) (-2000 -1000 nil))))
                (events "{\"event\": \"speech-end\", \"from\": 20000, \"to\": 30000, \"position\": 34800, \"peak\": 0.5, \"mean\": 0.4}")
                (should (equal (earwig--vad-spans proc) '((-500 5000 0.7) (-2000 -1000 nil)))))
            (delete-process proc)))))))

(ert-deftest earwig-test-stream-vad ()
  "With Pincer's VAD, speech is what it told, not what's loud.
Segments are cut at its pauses and sent without the silence around the
speech; speech it scored low doesn't count."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (earwig-test-with-vad proc
        (let ((earwig--stream-process proc)
              (earwig-dictation-pause 0.6)
              (earwig-vad-margin 0.3)
              (earwig-vad-min-score 0.5))
          ;; Loud, but not speech: music, say
          (earwig-test-say '(60 . 3000))
          (should-not earwig--stream-speech)
          ;; Nor are its levels measured
          (should-not earwig--stream-levels)
          ;; Speech from 1 s on, going on
          (process-put proc 'earwig-speech '((32000 nil nil)))
          (earwig-test-say '(20 . 3000))
          (should earwig--stream-speech)
          (should (= earwig--stream-quiet 0))
          (should (= earwig--stream-speech-end (* 80 960)))
          ;; It ended at 2 s, as Pincer says after its hangover: the pause
          ;; is counted from there, and cut in its middle
          (process-put proc 'earwig-speech '((32000 64000 0.9)))
          (earwig-test-say '(5 . 3000))
          (should (= earwig--stream-quiet (/ (- (* 85 960) 64000) 960)))
          (should (= earwig--stream-segment-start 0))
          (earwig-test-say '(5 . 3000))
          (should (= earwig--stream-segment-start (- (* 87 960) (* 10 960))))
          ;; Sent from 0.3 s before the speech to 0.3 s after it
          (should (= (length earwig-test-sent) 1))
          (should (= (file-attribute-size (file-attributes (car earwig-test-sent)))
                     (+ 44 (- (+ 64000 9600) (- 32000 9600)))))
          ;; Speech scored low isn't any
          (process-put proc 'earwig-speech '((90000 110000 0.3) (32000 64000 0.9)))
          (earwig-test-say '(40 . 3000))
          (should-not earwig--stream-speech)
          (should (= earwig--stream-speech-end 64000))
          (should (= (length earwig-test-sent) 1))
          ;; The longest segment is cut in a gap in the speech, or at
          ;; its quietest frame when there's none
          (should (= (earwig--stream-quietest earwig--stream-read 50)
                     (- earwig--stream-read (* 25 960))))
          (process-put proc 'earwig-speech '((0 nil nil)))
          (with-temp-file (earwig--stream-raw)
            (set-buffer-multibyte nil)
            (insert (earwig-test-frames '(20 . 3000) '(5 . 20) '(35 . 3000))))
          (should (= (earwig--stream-quietest (* 60 960) 50) (+ (* 24 960) 480)))
          (process-put proc 'earwig-speech '((40000 nil nil) (0 30000 0.9)))
          (should (= (earwig--stream-quietest (* 60 960) 50) 35000)))))))

(ert-deftest earwig-test-stream-vad-wake-cut ()
  "With Pincer's VAD, the wake word cuts before the speech it's in."
  (earwig-test-streaming
   (earwig-test-with-vad proc
     (let ((earwig--stream-process proc)
           (earwig-vad-min-score 0.5)
           (pos 96000))
       (cl-flet ((speech (&rest spans) (process-put proc 'earwig-speech spans)))
         (setq earwig--stream-read pos
               earwig--stream-segment-start 0)
         ;; Dictation, a pause, and the speech the wake word is in: in
         ;; the middle of the pause
         (speech '(70000 nil nil) '(10000 50000 0.9))
         (should (= (earwig--stream-wake-cut pos 70000) 60000))
         ;; Where it starts, if Pincer doesn't say: the speech going on
         (should (= (earwig--stream-wake-cut pos) 60000))
         ;; or the speech ended just before it
         (speech '(70000 90000 0.9) '(10000 50000 0.9))
         (should (= (earwig--stream-wake-cut pos) 60000))
         ;; In speech since before the segment: its start, and the text
         ;; is split at the wake word
         (speech '(-5000 nil nil))
         (should (= (earwig--stream-wake-cut pos -5000) 0))
         ;; Nothing said before it, or only what scored low
         (speech '(70000 nil nil) '(10000 50000 0.2))
         (should (= (earwig--stream-wake-cut pos 70000) 35000))
         (should-not (earwig--stream-loud-between 0 35000))
         (should (earwig--stream-loud-between 0 80000))
         ;; Not before the segment's start
         (setq earwig--stream-segment-start 80000)
         (should (= (earwig--stream-wake-cut pos 70000) 80000)))))))

(ert-deftest earwig-test-stream-vad-wake-keeps-dictation ()
  "Said in the same breath as dictation, the wake word keeps it showing.
With Pincer's VAD, the cut goes before the speech, so the segment is
the command from there; the dictation's provisional text, of that same
speech, still shows, before the command's mark."
  (with-temp-buffer
    (set-window-buffer nil (current-buffer))
    (earwig-test-stream-audio
      (earwig-test-with-vad proc
        (let ((earwig--stream-process proc)
              (earwig-vad-min-score 0.5)
              (earwig-wake-words '("zelda"))
              (earwig-provisional-command-display 'buffer)
              (earwig-command-pause 0.6)
              (earwig-recording-icon "D")
              (earwig-command-icon "C"))
          ;; Quiet, then speech from frame 20 on, going on
          (process-put proc 'earwig-speech `((,(* 20 960) nil nil)))
          (earwig-test-say '(20 . 20) '(100 . 3000))
          (earwig--stream-show-provisional "This is a test and then" 0 earwig--stream-read)
          (earwig-test-say '(20 . 3000))
          (earwig-stream-wake earwig--stream-read (* 20 960))
          (should (= earwig--stream-segment-start (* 10 960)))
          (should (equal earwig--stream-commands `((,(* 10 960) . command))))
          (should (equal (substring-no-properties
                          (overlay-get earwig--stream-overlay 'before-string))
                         "D This is a test and then C"))
          (earwig-test-say '(30 . 3000))
          (earwig--stream-show-provisional "This is a test and then Zelda delete last word."
                                           earwig--stream-segment-start earwig--stream-read)
          (should (equal (substring-no-properties
                          (overlay-get earwig--stream-overlay 'before-string))
                         "D This is a test and then C delete last word")))))))

(ert-deftest earwig-test-command-pause-vad ()
  "With Pincer's VAD, a command ends at a pause in its speech, over music too."
  (earwig-test-with-vad proc
    (let* ((file (make-temp-file "earwig-test-" nil ".wav"))
           (write (lambda (frames)
                    ;; Loud throughout
                    (let ((audio (earwig-test-frames (cons frames 3000))))
                      (with-temp-buffer
                        (set-buffer-multibyte nil)
                        (insert (earwig--wav-header (length audio)) audio)
                        (let ((coding-system-for-write 'no-conversion))
                          (write-region nil nil file nil 'silent))))))
           (earwig--record-file file)
           (earwig--record-process proc)
           (earwig--stream-pushed-to-talk nil)
           (earwig--record-auto-stop t)
           (earwig-command-pause 1.0)
           (earwig-unfinished-command-pause 2.0)
           (earwig-vad-min-score 0.5)
           (earwig--auto-stop-timer nil)
           (earwig--auto-stop-read 0)
           (earwig--auto-stop-levels nil)
           (earwig--auto-stop-speech nil)
           (earwig--auto-stop-quiet 0)
           (earwig--auto-stop-speech-end 0)
           (earwig--preview-size 0)
           (earwig--preview-heard nil)
           (earwig--record-final nil)
           (earwig--record-wake nil)
           (previews 0)
           stopped)
      (unwind-protect
          (cl-letf (((symbol-function 'earwig--stop-recorder) (lambda (_) (setq stopped t)))
                    ((symbol-function 'earwig--preview-tick)
                     (lambda ()
                       (cl-incf previews)
                       (setq earwig--preview-size (earwig--recorded-size file)))))
            ;; Music before speaking isn't speech
            (funcall write 60)
            (earwig--auto-stop-tick)
            (should-not earwig--auto-stop-speech)
            (should-not earwig--auto-stop-levels)
            ;; Speech going on
            (process-put proc 'earwig-speech '((57600 nil nil)))
            (funcall write 100)
            (earwig--auto-stop-tick)
            (should earwig--auto-stop-speech)
            (should (= earwig--auto-stop-speech-end 96000))
            (should (= earwig--auto-stop-quiet 0))
            ;; It ended: what's said is transcribed now, and it's complete,
            ;; but the pause isn't long enough yet
            (process-put proc 'earwig-speech '((57600 76800 0.9)))
            (earwig--auto-stop-tick)
            (should (= earwig--auto-stop-quiet 20))
            (should (= previews 1))
            (setq earwig--preview-heard (cons "Go to top." earwig--preview-size))
            (should-not stopped)
            ;; Over the music still, it stops after the command pause
            (funcall write 120)
            (earwig--auto-stop-tick)
            (should stopped)
            (should (equal earwig--record-final "Go to top."))
            ;; Speech scored low isn't any
            (setq stopped nil)
            (process-put proc 'earwig-speech '((57600 76800 0.2)))
            (earwig--auto-stop-tick)
            (should-not earwig--auto-stop-speech))
        (delete-file file)))))

(ert-deftest earwig-test-preview-after-speech ()
  "While the pause after a command is listened for, it's previewed only after new speech."
  (let* ((file (make-temp-file "earwig-test-" nil ".wav"))
         (proc (make-pipe-process :name "earwig-test" :noquery t))
         (write (lambda (bytes)
                  (with-temp-buffer
                    (set-buffer-multibyte nil)
                    (insert (earwig--wav-header bytes) (make-string bytes 0))
                    (let ((coding-system-for-write 'no-conversion))
                      (write-region nil nil file nil 'silent)))))
         (earwig--record-file file)
         (earwig--record-process proc)
         (earwig--preview-request nil)
         (earwig--preview-size 0)
         (earwig--auto-stop-timer 'timer)
         (earwig--auto-stop-speech-end 0)
         (earwig--stream-pushed-to-talk nil)
         (sent 0))
    (unwind-protect
        (cl-letf (((symbol-function 'earwig-server-transcribe)
                   (lambda (&rest _) (cl-incf sent) nil)))
          (funcall write 32000)
          ;; Nothing said yet
          (earwig--preview-tick)
          (should (= sent 0))
          (setq earwig--auto-stop-speech-end 20000)
          (earwig--preview-tick)
          (should (= sent 1))
          (should (= earwig--preview-size 32000))
          ;; Nothing said since
          (funcall write 64000)
          (earwig--preview-tick)
          (should (= sent 1))
          ;; Unless pushed to talk, or not listening for the pause
          (let ((earwig--stream-pushed-to-talk t))
            (earwig--preview-tick))
          (should (= sent 2))
          (funcall write 96000)
          (let ((earwig--auto-stop-timer nil))
            (earwig--preview-tick))
          (should (= sent 3)))
      (delete-process proc)
      (delete-file file))))

;;;; The tutorial

(defconst earwig-test-tutorial-directory
  (expand-file-name "../docs/tutorial/"
                    (file-name-directory (or load-file-name buffer-file-name)))
  "The tutorial's practice files.")

(defun earwig-test-tutorial-run (file steps)
  "Return (TEXT . REGION) after STEPS in a fresh copy of the practice FILE.
FILE nil is notes.org.  Point starts at the end.
A step starting with \"> \" is dictated there, the others are commands."
  (let ((inhibit-message t)
        (earwig-flash nil)
        (transient-mark-mode t))
    (with-temp-buffer
      (insert-file-contents (expand-file-name (or file "notes.org") earwig-test-tutorial-directory))
      (if (and file (string-suffix-p ".md" file)) (markdown-mode) (org-mode))
      (setq-local sentence-end-double-space nil)
      (goto-char (point-max))
      (dolist (step steps)
        (if (string-prefix-p "> " step)
            (earwig--insert-transcription (substring step 2) (point-marker))
          (earwig-run-command step)))
      (cons (buffer-string)
            (and (use-region-p)
                 (buffer-substring-no-properties (region-beginning) (region-end)))))))

(defconst earwig-test-tutorial-exercises
  '(;; Lessons 1 to 5, in notes.org
    (nil ("> Um, so this weekend we're going to the lake." "> I think we should leave early.")
         "So this weekend we're going to the lake. I think we should leave early.")
    (nil ("> Dear Sam comma thanks for the map period" "> Did you get the keys question mark"
          "> New paragraph." "> We need three things colon bread comma cheese and apples period")
         "Dear Sam, thanks for the map. Did you get the keys?\n\nWe need three things: bread, cheese and apples.")
    ;; Lesson 2 after Lesson 1, on a paragraph of its own
    (nil ("> Um, so this weekend we're going to the lake." "> I think we should leave early."
          "> New paragraph." "> Dear Sam comma thanks for the map period")
         "I think we should leave early.\n\nDear Sam, thanks for the map.")
    (nil ("> The trip took a literal period of time.") "The trip took a period of time.")
    (nil ("> Quote, see you there, exclamation mark quote, she said.") "\"See you there!\" she said.")
    (nil ("> We leave on Friday." "> Maybe Saturday." "scratch that") "We leave on Friday.")
    (nil ("> We leave on Friday after work, or maybe not." "delete last three words")
         "We leave on Friday after work.")
    (nil ("> We should stop for." "> Dinner on the way." "join last sentence")
         "We should stop for dinner on the way.")
    (nil ("> I think so." "> Then we go." "join last sentence with comma") "I think so, then we go.")
    (nil ("> We should rent a boat on Sunday." "rewrite from boat" "> Canoe on Saturday.")
         "We should rent a canoe on Saturday.")
    (nil ("> New heading. Weekend at the lake. We leave on Friday." "> New subheading. Packing."
          "> New item, sleeping bags." "> New item, sunscreen." "> New sub item, the strong one."
          "> New heading. Food." "> New checkbox, bread." "> New checkbox, cheese.")
         "* Weekend at the lake
We leave on Friday.
** Packing
- Sleeping bags
- Sunscreen
  - The strong one
** Food
- [ ] Bread
- [ ] Cheese")
    (nil ("> We need a new item for the list.") "We need a new item for the list.")
    ;; Lesson 6
    ("practice.org" ("capitalize hiking") "Sam wants to go Hiking on Saturday.")
    ("practice.org" ("delete last sentence")
     "The [[https://example.com/cabins][cabin booking page]] lists two cabins.\n")
    ("practice.org" ("select last two words") nil "a fireplace")
    ("practice.org" ("title case the heading with open questions") "* Open Questions")
    ("practice.org" ("uppercase the word coffee") "- COFFEE")
    ("practice.org" ("select hiking" "uppercase that") "go HIKING on")
    ;; Lesson 7
    ("practice.org" ("go after hours" "select this sentence") nil "The drive takes about three hours.")
    ("practice.org" ("go after hours" "select next sentence") nil "We should stop for dinner on the way.")
    ("practice.org" ("go after hours" "select last sentence")
     nil "We leave on Friday after work.")
    ("practice.org" ("go after hours" "select the third word") nil "takes")
    ("practice.org" ("go after hours" "select this paragraph")
     nil "We leave on Friday after work. The drive takes about three hours. We should stop for dinner on the way.")
    ("practice.org" ("go after hours" "select this section") nil
     "* Plan
We leave on Friday after work. The drive takes about three hours. We should stop for dinner on the way.

Sam wants to go hiking on Saturday. Alex would rather rent a boat. Maybe we can do both.")
    ("practice.org" ("go after hours" "select next heading") nil "Packing")
    ("practice.org" ("go after jackets" "select this item") nil "- Rain jackets")
    ("practice.org" ("go after jackets" "select next item") nil "- Board games")
    ("practice.org" ("go after jackets" "select the first two items") nil "- Sleeping bags\n- Sunscreen")
    ("practice.org" ("go after jackets" "uppercase this line") "- RAIN JACKETS\n")
    ("practice.org" ("go after jackets" "uppercase the third through fifth items")
     "- RAIN JACKETS\n- BOARD GAMES\n- COFFEE\n")
    ;; Lesson 8
    ("practice.org" ("delete the sentence with dinner")
     "We leave on Friday after work. The drive takes about three hours.\n")
    ("practice.org" ("delete the last item of the section with open questions")
     "* Open questions\n- Who brings the tent?\n* TODO")
    ("practice.org" ("uppercase the first word of every item in the section with open questions")
     "- WHO brings the tent?\n- DO we need a fishing license?")
    ("practice.org" ("select the item with coffee") nil "- Coffee")
    ("practice.org" ("select the second sentence of the paragraph with hiking")
     nil "Alex would rather rent a boat.")
    ("practice.org" ("delete every checkbox with cheese") "- [ ] Bread\n- [ ] Apples")
    ("practice.org" ("select the third item of the section with packing") nil "- Rain jackets")
    ("practice.org" ("check the item with cheese") "- [ ] Bread\n- [X] Cheese\n")
    ("practice.org" ("toggle bread") "- [X] Bread\n- [ ] Cheese\n")
    ("practice.org" ("check every checkbox in the section with food")
     "- [X] Bread\n- [X] Cheese\n- [X] Apples\n- [X] Marshmallows\n")
    ("practice.org" ("check every checkbox in the section with food" "uncheck all")
     "- [ ] Bread\n- [ ] Cheese\n- [ ] Apples\n- [ ] Marshmallows\n")
    ("practice.org" ("capitalize each of hiking boat and dinner")
     "stop for Dinner on the way.\n\nSam wants to go Hiking on Saturday. Alex would rather rent a Boat.")
    ;; Lesson 9
    ("practice.org" ("delete from rather through boat") "Alex would. Maybe we can do both.")
    ("practice.org" ("go before rather" "rewrite the rest of the sentence" "> prefer a canoe period")
     "Alex would prefer a canoe. Maybe we can do both.")
    ("practice.org" ("go before rather" "delete until boat") "Alex would. Maybe we can do both.")
    ("practice.org" ("go before rather" "delete till boat") "Alex would. Maybe we can do both.")
    ("practice.org" ("go before rather" "rewrite until boat" "> prefer a canoe")
     "Alex would prefer a canoe. Maybe we can do both.")
    ("practice.org" ("delete to go") "Sam wants hiking on Saturday.")
    ("practice.org" ("go before rather" "delete back to the start of the sentence")
     "Saturday. Rather rent a boat. Maybe")
    ("practice.org" ("go before rather" "select from Sam through boat")
     nil "Sam wants to go hiking on Saturday. Alex would rather rent a boat")
    ;; Lesson 10
    ("practice.org" ("go to the heading with food" "select this heading") nil "Food")
    ("practice.org" ("go after hours" "go to the next link" "select this link")
     nil "[[https://example.com/cabins][cabin booking page]]")
    ("practice.org" ("go after jackets" "go to the last item of this list" "select this item")
     nil "- Coffee")
    ("practice.org" ("go after hours" "go to the next heading" "next one" "next one" "previous one"
                     "select this heading")
     nil "Food")
    ("practice.org" ("go after hours" "continue" "> or four with traffic")
     "about three hours or four with traffic. We should")
    ;; Lesson 11
    ("practice.org" ("go after hours" "continue this sentence" "> or four with traffic")
     "about three hours or four with traffic. We should")
    ("practice.org" ("add to the paragraph with hiking" "> Jo just wants to sleep.")
     "Maybe we can do both. Jo just wants to sleep.\n")
    ("practice.org" ("continue after the paragraph with hiking" "> Jo will bring the snacks.")
     "Maybe we can do both.\n\nJo will bring the snacks.\n* Packing")
    ("practice.org" ("go after hours" "continue at the start of this sentence" "> Honestly,")
     "Honestly, the drive takes")
    ("practice.org" ("go to bottom" "rewrite last sentence" "> It sleeps four." "go back")
     "lists two cabins. It sleeps four.\n")
    ("practice.org" ("go after boat" "rewrite from rent" "> take the canoe")
     "Alex would rather take the canoe. Maybe")
    ("practice.org" ("go before would" "rewrite the rest of the sentence" "> wants to fish period")
     "Alex wants to fish. Maybe")
    ("practice.org" ("go into the heading with food" "> New checkbox, pasta." "go back")
     "- [ ] Marshmallows\n- [ ] Pasta\n* Open questions")
    ;; Lesson 12
    ("practice.org" ("replace Friday with Thursday") "We leave on Thursday after work.")
    ("practice.org" ("replace cabin with cottage everywhere")
     "* TODO Book the cottage\nThe [[https://example.com/cabins][cottage booking page]] lists two cabins.")
    ("practice.org" ("replace the second item of the section with open questions with who brings the stove")
     "- Who brings the tent?\n- Who brings the stove?\n")
    ("practice.org" ("replace the second word of the heading with open questions with issues")
     "* Open issues\n")
    ("practice.org" ("replace the last sentence with it sleeps four") "lists two cabins. It sleeps four.\n")
    ;; Lesson 13
    ("practice.org" ("format bold fireplace") "The small one has a *fireplace*.")
    ("practice.org" ("format italic last sentence") "/The small one has a fireplace./")
    ("practice.org" ("format strike through the item with coffee") "- +Coffee+")
    ("practice.org" ("format code the word cabins") "lists two ~cabins~.")
    ("practice.org" ("format bold the first word of every item in the section with packing")
     "- *Sleeping* bags\n- *Sunscreen*\n- *Rain* jackets\n- *Board* games\n- *Coffee*\n** Food\n- [ ] *Bread*")
    ("practice.org" ("format bold fireplace" "format bold fireplace") "has a fireplace.")
    ;; Lesson 14
    ("practice.org" ("move the item with coffee under the heading with food")
     "- Board games\n** Food\n- [ ] Bread\n- [ ] Cheese\n- [ ] Apples\n- [ ] Marshmallows\n- Coffee\n")
    ("practice.org" ("move the item with coffee before the item with sunscreen")
     "- Sleeping bags\n- Coffee\n- Sunscreen\n")
    ("practice.org" ("move the section with open questions after the section with plan")
     "do both.\n* Open questions\n- Who brings the tent?\n- Do we need a fishing license?\n* Packing")
    ("practice.org" ("move last sentence to the start of this paragraph")
     "The small one has a fireplace. The [[https://example.com/cabins][cabin booking page]] lists two cabins.")
    ("practice.org" ("swap the item with bread with the item with apples")
     "- [ ] Apples\n- [ ] Cheese\n- [ ] Bread\n")
    ("practice.org" ("swap Friday with Saturday") "We leave on Saturday after work.")
    ("practice.org" ("copy the item with sunscreen under the heading with open questions")
     "- Do we need a fishing license?\n- Sunscreen\n* TODO")
    ("practice.org" ("duplicate the item with coffee") "- Coffee\n- Coffee\n")
    ("practice.org" ("wrap fireplace in quotes") "has a \"fireplace\".")
    ("practice.org" ("wrap last two words in parentheses") "has (a fireplace).")
    ("practice.org" ("wrap after work in commas") "We leave on Friday, after work.")
    ("practice.org" ("new item under the item with board games" "> Cards")
     "- Board games\n  - Cards\n- Coffee")
    ("practice.org" ("duplicate the item with coffee and then replace coffee with tea in that")
     "- Coffee\n- Tea\n")
    ;; Lesson 15
    ("practice.org" ("go to bottom select last sentence format bold")
     "lists two cabins. *The small one has a fireplace.*")
    ("practice.org" ("replace Friday with Thursday and then replace Saturday with Sunday")
     "on Thursday after work")
    ("practice.org" ("move the second through fourth items of the section with packing under the heading with open questions and then format bold the first word of every item in that")
     "* Packing
- Sleeping bags
- Coffee
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
* Open questions
- Who brings the tent?
- Do we need a fishing license?
- *Sunscreen*
- *Rain* jackets
- *Board* games
")
    ;; Lesson 16
    ("practice.org" ("continue after the paragraph with hiking"
                     "> I called Sam today. The cabin has room for six."
                     "replace six with five in last sentence" "> We still need a tent."
                     "new item under the heading with open questions" "> Who brings the stove?"
                     "go back" "> Alex will buy the food."
                     "move the item with coffee under the heading with food and then format bold that")
     "* Plan
We leave on Friday after work. The drive takes about three hours. We should stop for dinner on the way.

Sam wants to go hiking on Saturday. Alex would rather rent a boat. Maybe we can do both.

I called Sam today. The cabin has room for five. We still need a tent. Alex will buy the food.
* Packing
- Sleeping bags
- Sunscreen
- Rain jackets
- Board games
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
- *Coffee*
* Open questions
- Who brings the tent?
- Do we need a fishing license?
- Who brings the stove?
")
    ;; Lesson 18
    ("practice.md" ("format bold the item with coffee") "- **Coffee**")
    ("practice.md" ("format italic sunscreen") "- _Sunscreen_")
    ("practice.md" ("format underline the word plan") "## <u>Plan</u>")
    ("practice.md" ("move the item with coffee under the heading with plan")
     "on the way.\n- Coffee\n")
    ("practice.md" ("swap the section with packing with the section with plan")
     "# Weekend at the lake\n\n## Packing")
    ("practice.md" ("new checkbox under the heading with open questions" "> Bring a map")
     "- Do we need a fishing license?\n- [ ] Bring a map")
    ;; Lesson 19
    ("practice.org" ("mark done") "* DONE Book the cabin")
    ("practice.org" ("schedule for tomorrow") "* TODO Book the cabin\nSCHEDULED: <"))
  "The tutorial's exercises: (FILE STEPS TEXT [REGION]).
After STEPS in FILE, as `earwig-test-tutorial-run' takes them, the buffer
has TEXT in it, unless it's nil, and REGION is selected, if given.")

(ert-deftest earwig-test-tutorial-exercises ()
  "What docs/tutorial.md says each exercise gives."
  (let ((markdown (require 'markdown-mode nil t)))
    (pcase-dolist (`(,file ,steps ,text . ,region) earwig-test-tutorial-exercises)
      (when (or markdown (not (and file (string-suffix-p ".md" file))))
        (ert-info ((format "%s: %S" (or file "notes.org") steps))
          (pcase-let ((`(,buffer . ,selected) (earwig-test-tutorial-run file steps)))
            (when text
              (should (string-search text buffer)))
            (when region
              (should (equal selected (car region))))))))))

(ert-deftest earwig-test-tutorial ()
  "`earwig-tutorial' opens fresh copies, and starts over when run again."
  (let ((guide (expand-file-name "tutorial.md" earwig-tutorial-directory))
        (inhibit-message t)
        first)
    (unwind-protect
        (progn
          (earwig-tutorial)
          (should (equal (buffer-name) "notes.org"))
          (should (derived-mode-p 'org-mode))
          (should (string-prefix-p "# Use this buffer for tutorial parts 1 & 2" (buffer-string)))
          (should (eobp))
          (should (equal (mapcar #'buffer-name earwig-tutorial--buffers)
                         '("practice.md" "practice.org" "notes.org")))
          (should (equal (window-buffer (window-left (selected-window)))
                         (get-file-buffer guide)))
          (should (with-current-buffer (get-file-buffer guide) buffer-read-only))
          (with-current-buffer "practice.org"
            (should (derived-mode-p 'org-mode))
            (should-not sentence-end-double-space)
            (should (string-prefix-p "#+TITLE: Weekend at the lake" (buffer-string)))
            (erase-buffer))
          ;; Reset starts one buffer over, with its local settings
          (with-current-buffer "practice.org"
            (should (equal (buffer-string) ""))
            (earwig-tutorial-reset)
            (should (string-prefix-p "#+TITLE: Weekend at the lake" (buffer-string)))
            (should-not (buffer-modified-p))
            (should-not sentence-end-double-space)
            (should (derived-mode-p 'org-mode))
            (erase-buffer))
          (with-current-buffer "notes.org"
            (insert "Some notes.")
            (goto-char (point-min))
            (earwig-tutorial-reset)
            (should (string-prefix-p "# Use this buffer" (buffer-string)))
            (should-not (string-search "Some notes." (buffer-string)))
            (should (eobp)))
          (with-temp-buffer
            (should-error (earwig-tutorial-reset) :type 'user-error))
          (setq first earwig-tutorial--directory)
          (earwig-tutorial)
          ;; Fresh copies, in a new directory; the old one is gone
          (should-not (equal earwig-tutorial--directory first))
          (should-not (file-exists-p first))
          (with-current-buffer "practice.org"
            (should (string-prefix-p "#+TITLE:" (buffer-string)))
            (should-not (buffer-modified-p))))
      (earwig-tutorial--clean-up)
      (when (get-file-buffer guide)
        (kill-buffer (get-file-buffer guide))))))

(ert-deftest earwig-test-command-verb-forms ()
  "A command's verb heard in another form reads as the command."
  (dolist (case '(("stopped dictation" earwig-say-stop-dictation)
                  ("Stops dictating." earwig-say-stop-dictation)
                  ("stopping the dictation" earwig-say-stop-dictation)
                  ("stop dictated" earwig-say-stop-dictation)
                  ("continued" earwig-say-continue)
                  ("Continuing." earwig-say-continue)
                  ("continued this sentence" earwig-say-continue-target)
                  ("continued where I stopped" earwig-say-continue-left-off)
                  ("continue where I left off" earwig-say-continue-left-off)
                  ("scratched that" earwig-say-scratch-that)
                  ("undid that" earwig-say-undo)
                  ("redone" earwig-say-redo)
                  ("kept going" earwig-say-continue)
                  ("copied that" earwig-say-edit)
                  ("selected last sentence" earwig-say-edit)
                  ("deleted this line" earwig-say-edit)
                  ("title cased the heading with open questions" earwig-say-edit)
                  ("titlecased the heading with open questions" earwig-say-edit)
                  ("Title-cased this line" earwig-say-edit)
                  ("upper cased this line" earwig-say-edit)
                  ("lowercased that" earwig-say-edit)
                  ("re-do" earwig-say-redo)))
    (should (eq (car (earwig-find-command (car case))) (cadr case)))))

(ert-deftest earwig-test-command-verb-forms-chained ()
  "After a chain word, a verb in another form is read in the command's form."
  (should (equal (mapcar #'cadr (earwig-find-commands
                                 "selected last sentence and then cuts that"))
                 '(earwig-say-edit earwig-say-edit))))

(ert-deftest earwig-test-command-verb-forms-only-if-needed ()
  "A command that reads as said keeps its words, free text and all."
  ;; "stopped" is the command's own word here
  (should (equal (earwig-target-spec (nth 2 (earwig-find-command "select stopped")))
                 '(words "stopped")))
  (should (equal (nth 3 (earwig--reading "replace stopped with stop")) "replace stopped with stop"))
  ;; Only a command's first word changes, not free text after it
  (should (equal (earwig--command-base-forms "selected stopped") "select stopped"))
  ;; Words that aren't a form of a command word stay
  (should (equal (earwig--command-base-forms "hello there") "hello there"))
  (should (null (earwig-find-command "stopped"))))

(ert-deftest earwig-test-command-words-run-together ()
  "Two words of a command heard as one read as the two."
  (should (equal (earwig--command-base-forms "deletelast word") "delete last word"))
  (should (eq (car (earwig-find-command "deletelast word")) 'earwig-say-edit))
  (should (eq (car (earwig-find-command "Selectlast sentence.")) 'earwig-say-edit))
  ;; A word that isn't two command words stays
  (should (equal (earwig--command-base-forms "hellothere") "hellothere"))
  ;; Only when it doesn't read as said
  (should (equal (earwig-target-spec (nth 2 (earwig-find-command "select deletelast")))
                 '(words "deletelast"))))

(ert-deftest earwig-test-command-word-fixes-user-commands ()
  "Verb forms and words run together are fixed for your own commands too."
  (earwig-test-with-rules (earwig-test-write earwig-test-web-search earwig-test-cancel-timer
                                             earwig-test-done)
    (phony-defun earwig-test-write ("write" (? "it") "down")
      (ignore))
    (phony-defun earwig-test-web-search ("web" (| "search" "lookup") (query earwig-text))
      query)
    (phony-defun earwig-test-cancel-timer ("cancel" "timer")
      (ignore))
    (phony-defun earwig-test-done "done"
      (ignore))
    ;; Irregular forms of your own verbs
    (should (equal (earwig-find-command "Wrote it down.") '(earwig-test-write)))
    (should (equal (earwig-find-command "written down") '(earwig-test-write)))
    ;; A doubled l, as British spelling has it
    (should (equal (earwig-find-command "cancelled timer") '(earwig-test-cancel-timer)))
    ;; Your words run together
    (should (equal (earwig-find-command "websearch for owls") '(earwig-test-web-search "for owls")))
    ;; A word that's a command of its own isn't another's form
    (should (equal (earwig-find-command "done") '(earwig-test-done))))
  ;; An irregular form only counts for a verb a command has
  (should (equal (earwig--command-base-forms "wrote it down") "wrote it down")))

(ert-deftest earwig-test-stream-woken-split-other-wake-word ()
  "A wake word other than \"Zelda\", heard as something like it, is dropped too."
  (let ((earwig-wake-words '("hey jarvis")))
    (should (equal (earwig--stream-woken-split "This is a test, hay Jarvis go to top.")
                   '("This is a test." . "go to top.")))
    (should (equal (earwig--stream-woken-split "This is a test, Zelda go to top.")
                   '("This is a test, Zelda" . "go to top.")))))

(ert-deftest earwig-test-word-stems ()
  (should (member "stop" (earwig--word-stems "stopped")))
  (should (member "stop" (earwig--word-stems "stopping")))
  (should (member "stop" (earwig--word-stems "stops")))
  (should (member "continue" (earwig--word-stems "continued")))
  (should (member "continue" (earwig--word-stems "continuing")))
  (should (member "copy" (earwig--word-stems "copied")))
  (should (member "cut" (earwig--word-stems "cutting")))
  (should (member "search" (earwig--word-stems "searches")))
  (should (member "close" (earwig--word-stems "closes")))
  (should-not (earwig--word-stems "go")))

(ert-deftest earwig-test-dictation-command ()
  (dolist (said '("dictation" "Dictation." "start dictation"))
    (should (equal (earwig-find-command said) '(earwig-say-dictation)))))

(defun earwig-test-flashed ()
  "Return the texts that flash in the current buffer, in order."
  (sort (mapcar (lambda (overlay)
                  (buffer-substring-no-properties (overlay-start overlay) (overlay-end overlay)))
                (seq-filter (lambda (overlay) (eq (overlay-get overlay 'face) 'earwig-flash))
                            (overlays-in (point-min) (point-max))))
        #'string<))

(ert-deftest earwig-test-flash-changes ()
  "With `earwig-flash', what a command changed in place flashes."
  (let ((earwig-flash t)
        (inhibit-message t))
    (earwig-test-buffer "- Sleeping bags\n- coffee\nThe small one has a fireplace.|" #'org-mode
      (earwig-run-command "capitalize coffee")
      (should (equal (earwig-test-flashed) '("Coffee")))
      (remove-overlays)
      (earwig-run-command "uppercase every item")
      (should (equal (earwig-test-flashed) '("- COFFEE" "- SLEEPING BAGS")))
      (remove-overlays)
      (earwig-run-command "format bold fireplace")
      (should (equal (earwig-test-flashed) '("*fireplace*")))
      (remove-overlays)
      (earwig-run-command "replace small with big")
      (should (equal (earwig-test-flashed) '("big"))))
    (earwig-test-buffer "We should stop for. Dinner on the way.|" #'text-mode
      (earwig-run-command "join last sentence")
      (should (equal (earwig-test-flashed) '(" dinner on the way."))))
    (earwig-test-buffer "* TODO Book the cabin\nSome text.|" #'org-mode
      (earwig-run-command "mark done")
      (should (equal (earwig-test-flashed) '("* DONE Book the cabin")))))
  (let ((earwig-flash nil)
        (inhibit-message t))
    (earwig-test-buffer "- coffee|" #'org-mode
      (earwig-run-command "capitalize coffee")
      (should-not (earwig-test-flashed)))))

(ert-deftest earwig-test-case-unchanged-says-so ()
  "A case verb that changes nothing says so, or it looks as if it didn't run."
  (let ((messages nil))
    (cl-letf (((symbol-function 'message)
               (lambda (format &rest args)
                 (when format (push (apply #'format-message format args) messages)))))
      (earwig-test-buffer "- Sleeping bags|" #'org-mode
        (earwig-run-command "capitalize sleeping")))
    (should (member "\"Sleeping\" is capitalized already" messages))))

(ert-deftest earwig-test-word-without-the ()
  "\"word WORDS\" is those words, as \"the word WORDS\" is."
  (should (equal (earwig-test-buffer "Is it here? Yes it is.|" #'text-mode
                   (let ((inhibit-message t))
                     (earwig-run-command "delete word it")))
                 "Is it here? Yes is."))
  (should (equal (earwig-target-spec (nth 2 (earwig-find-command "delete word next")))
                 '(words "next"))))

(provide 'earwig-test)
;;; earwig-test.el ends here
