;;; earwig-fix.el --- Teaching Earwig a misheard voice command  -*- lexical-binding: t; -*-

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

;; "fix command" (`earwig-fix-command') teaches Earwig what a misheard
;; voice command meant, so it reads the next time:
;;
;;  1. The misheard command is the last one that read as none, or one
;;     said after it, "fix command sell it last sentence", or typed.
;;  2. A list of the commands it may have meant opens, closest first,
;;     made by putting a command's own words in place of the words
;;     that sound like them; or the meant one is typed.
;;  3. The words that differ become corrections, as "sell it" =>
;;     "select", in `earwig-corrections-commands-learned': for that
;;     command only, or for all.  Free text the command takes, as the
;;     name in "find note NAME", isn't learned.
;;  4. The command runs.
;;
;; The lists are `earwig-choose''s, so they're chosen from by voice:
;; "choose 2".

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'earwig-grammar)
(require 'earwig-cleanup)
(require 'earwig-choose)

(declare-function earwig--pattern-help "earwig-commands" (pattern &optional inner))

(defconst earwig--fix-most 8
  "The most commands \"fix command\" offers to choose from.")

;;;; Guessing what was meant

(defun earwig--fix-rules (grammar)
  "Return the rules of GRAMMAR a misheard command may have meant."
  (seq-remove (lambda (rule) (or (get rule 'earwig-fix-skip) (get rule 'earwig-separator)))
              (earwig--phony-interactive-rules grammar)))

(defun earwig--fix-similarity (a b)
  "Return how alike the words A and B are, from 0 to 1, spaces aside."
  (let ((a (string-replace " " "" a))
        (b (string-replace " " "" b)))
    (- 1.0 (/ (float (string-distance a b)) (max 1 (length a) (length b))))))

(defun earwig--fix-guesses (heard)
  "Return ((TEXT . RULE)...): the commands HEARD may have meant, closest first.
Each TEXT is HEARD with some of its words in place of words of a
command that sound like them, and reads as one command, of RULE."
  (let* ((grammar (earwig--grammar))
         (rules (earwig--fix-rules grammar))
         (words (split-string (downcase heard)))
         (n (length words))
         (phrases (seq-filter (lambda (phrase) (>= (length phrase) 3))
                              (delete-dups
                               (mapcan (lambda (rule)
                                         (mapcar #'downcase (earwig--phony-rule-phrases rule grammar)))
                                       rules))))
         scored)
    (dolist (phrase phrases)
      (let ((said (split-string phrase)))
        (dotimes (i n)
          (cl-loop for length from 1 to (min (- n i) (+ (length said) 2))
                   for span = (seq-subseq words i (+ i length))
                   unless (equal span said)
                   do (let ((score (earwig--fix-similarity (string-join span " ") phrase)))
                        (when (>= score 0.5)
                          (push (cons score (string-join (append (seq-take words i) said
                                                                 (nthcdr (+ i length) words))
                                                         " "))
                                scored)))))))
    (let ((tried (make-hash-table :test #'equal))
          (per-rule (make-hash-table :test #'eq))
          (parses 0)
          guesses)
      (dolist (entry (sort scored (lambda (a b) (> (car a) (car b)))))
        (let ((text (cdr entry)))
          (when (and (< (length guesses) earwig--fix-most) (< parses 60)
                     (not (gethash text tried)))
            (puthash text t tried)
            (cl-incf parses)
            (let ((commands (seq-remove (lambda (command) (get (cadr command) 'earwig-separator))
                                        (ignore-errors (earwig-find-commands text)))))
              (when (and (= (length commands) 1)
                         (memq (cadr (car commands)) rules)
                         (< (gethash (cadr (car commands)) per-rule 0) 2))
                (cl-incf (gethash (cadr (car commands)) per-rule 0))
                (push (cons text (cadr (car commands))) guesses))))))
      (nreverse guesses))))

(defun earwig--fix-rule-help (rule)
  "Return the voice command RULE as \"what can I say\" shows it, in short."
  (or (car (split-string (car (split-string (or (get rule 'earwig-help) "") "\n"))
                         " \\{2,\\}" t))
      (if (fboundp 'earwig--pattern-help)
          (earwig--pattern-help (earwig--phony-rule-pattern rule (earwig--grammar)))
        (symbol-name rule))))

;;;; What to learn

(defun earwig--fix-free-words (ast word phrase)
  "Return the stretches of free text in AST, in order, each a list of words.
WORD and PHRASE are the rules that provide Phony's `word' and `phrase'."
  (let (stretches)
    (cl-labels ((walk (node)
                  (when (consp node)
                    (if (memq (car node) (list word phrase))
                        (push (split-string
                               (downcase (mapconcat (lambda (x) (if (stringp x) x ""))
                                                    (flatten-tree (cdr node)) " ")))
                              stretches)
                      (mapc #'walk (cdr node))))))
      (walk ast))
    (nreverse stretches)))

(defun earwig--fix-filled (reading)
  "Return a vector, for each word of READING, non-nil if it's free text.
READING is from `earwig--reading'.  Free text is what a command takes
as it's said, as a number or the name in \"find note NAME\"."
  (pcase-let* ((`(,tokens ,table ,best ,_) reading)
               (grammar (earwig--grammar))
               (word (earwig--phony-interface-provider 'word grammar))
               (phrase (earwig--phony-interface-provider 'phrase grammar))
               (words (vconcat (mapcar (lambda (token) (downcase (car token))) tokens)))
               (filled (make-vector (length words) nil)))
    (dolist (candidate (earwig--path table best 0) filled)
      (let ((pos (earwig--candidate-start candidate))
            (end (earwig--candidate-end candidate)))
        (dolist (stretch (earwig--fix-free-words (earwig--candidate-ast candidate) word phrase))
          (let ((length (length stretch)))
            (when-let* ((at (cl-loop for i from pos to (- end length)
                                     when (equal (append (seq-subseq words i (+ i length)) nil)
                                                 stretch)
                                     return i)))
              (cl-loop for i from at below (+ at length) do (aset filled i t))
              (setq pos (+ at length)))))))))

(defun earwig--fix-hunks (a b)
  "Return where the lists of words A and B differ, as (AI AJ BI BJ)...
A from AI to AJ is B from BI to BJ; the words around them are the same."
  (let* ((a (vconcat a)) (b (vconcat b))
         (n (length a)) (m (length b))
         (lcs (make-vector (* (1+ n) (1+ m)) 0))
         (at (lambda (i j) (aref lcs (+ (* i (1+ m)) j))))
         hunks)
    (cl-loop for i from (1- n) downto 0
             do (cl-loop for j from (1- m) downto 0
                         do (aset lcs (+ (* i (1+ m)) j)
                                  (if (equal (aref a i) (aref b j))
                                      (1+ (funcall at (1+ i) (1+ j)))
                                    (max (funcall at (1+ i) j) (funcall at i (1+ j)))))))
    (let ((i 0) (j 0) start)
      (while (or (< i n) (< j m))
        (if (and (< i n) (< j m) (equal (aref a i) (aref b j)))
            (progn
              (when start
                (push (list (car start) i (cdr start) j) hunks)
                (setq start nil))
              (cl-incf i)
              (cl-incf j))
          (unless start
            (setq start (cons i j)))
          (if (and (< i n) (or (>= j m) (>= (funcall at (1+ i) j) (funcall at i (1+ j)))))
              (cl-incf i)
            (cl-incf j))))
      (when start
        (push (list (car start) n (cdr start) m) hunks)))
    (nreverse hunks)))

(defun earwig--fix-split-hunks (hunks filled)
  "Return HUNKS, from `earwig--fix-hunks', split where free text starts or ends.
FILLED is from `earwig--fix-filled'.  Only a hunk of as many words on
both sides is split, a word for a word, so a command's own words
learn apart from the free text next to them."
  (mapcan
   (pcase-lambda (`(,ai ,aj ,bi ,bj))
     (if (/= (- aj ai) (- bj bi))
         (list (list ai aj bi bj))
       (let (parts)
         (cl-loop for k from 0 below (- bj bi)
                  for free = (aref filled (+ bi k))
                  do (if (and parts (eq free (nth 4 (car parts))))
                         (setf (nth 1 (car parts)) (+ ai k 1)
                               (nth 3 (car parts)) (+ bi k 1))
                       (push (list (+ ai k) (+ ai k 1) (+ bi k) (+ bi k 1) free) parts)))
         (mapcar (lambda (part) (seq-take part 4)) (nreverse parts)))))
   hunks))

(defun earwig--fix-pairs (heard meant filled)
  "Return (PAIRS . SKIPPED), the corrections that make HEARD read as MEANT.
Both are lists of words, lowercase; FILLED is for MEANT, from
`earwig--fix-filled'.  Each pair is (WRONG . RIGHT).  A word left out
or put in takes a word next to it along, as there's nothing to replace
otherwise.  SKIPPED are the pairs for free text, which aren't learned."
  (let ((n (length heard)) (m (length meant))
        pairs skipped)
    (pcase-dolist (`(,ai ,aj ,bi ,bj) (earwig--fix-split-hunks
                                       (earwig--fix-hunks heard meant) filled))
      (when (or (= ai aj) (= bi bj))
        (cond ((and (< aj n) (< bj m)) (cl-incf aj) (cl-incf bj))
              ((and (> ai 0) (> bi 0)) (cl-decf ai) (cl-decf bi))))
      (let ((pair (cons (string-join (seq-subseq heard ai aj) " ")
                        (string-join (seq-subseq meant bi bj) " "))))
        (unless (or (string-empty-p (car pair)) (string-empty-p (cdr pair)))
          (if (cl-loop for i from bi below bj thereis (aref filled i))
              (push pair skipped)
            (push pair pairs)))))
    (cons (nreverse pairs) (nreverse skipped))))

(defun earwig--fix-entries (pairs rule)
  "Return PAIRS, (WRONG . RIGHT), as entries of the learned corrections for RULE."
  (mapcar (lambda (pair) (list (car pair) (cdr pair) rule)) pairs))

(defun earwig--fix-reads-p (heard meant pairs rule)
  "Non-nil if HEARD reads as MEANT with PAIRS learned for RULE, nil for all."
  (let* ((earwig-corrections-commands-learned
          (append earwig-corrections-commands-learned (earwig--fix-entries pairs rule)))
         (reading (earwig--reading heard t)))
    (and reading (equal (earwig--command-text (nth 3 reading)) meant))))

(defun earwig--fix-remember (pairs rule)
  "Add PAIRS, (WRONG . RIGHT), for RULE to the learned corrections, and save them.
RULE nil is for all commands.  They replace those learned for the same
WRONG and RULE."
  (customize-save-variable
   'earwig-corrections-commands-learned
   (append (seq-remove (lambda (entry)
                         (and (eq (caddr entry) rule)
                              (cl-some (lambda (pair) (string-equal-ignore-case (car pair) (car entry)))
                                       pairs)))
                       earwig-corrections-commands-learned)
           (earwig--fix-entries pairs rule))))

(defun earwig--fix-describe (pairs)
  "Return PAIRS, (WRONG . RIGHT), as \"WRONG\" → \"RIGHT\", ..."
  (mapconcat (lambda (pair) (format "\"%s\" → \"%s\"" (car pair) (cdr pair))) pairs ", "))

;;;; Fixing

(defun earwig--fix-read-heard ()
  "Read the misheard command, offering the last one that read as none."
  (read-string "Fix the command, as misheard: " (car earwig--unread-command)))

;;;###autoload
(defun earwig-fix-command (&optional heard)
  "Teach Earwig what the misheard voice command HEARD meant.
HEARD is by default the last command that read as none; interactively,
it's read, with that to start from.  A list of the commands it may
have meant opens, see `earwig-choose', or the meant one is typed.  The
words that differ are learned in `earwig-corrections-commands-learned',
for that command or for all, and it runs."
  (interactive (list (earwig--fix-read-heard)))
  (let ((heard (earwig--command-text
                (or heard (car earwig--unread-command) (earwig--fix-read-heard)))))
    (when (string-empty-p heard)
      (user-error "No command to fix"))
    (when (earwig--reading heard t)
      (user-error "\"%s\" reads as a command, so there's nothing to fix" heard))
    (earwig-choose (format "Fix \"%s\": what did you mean?" heard)
                   (append (mapcar (pcase-lambda (`(,text . ,rule))
                                     (cons (format "%-30s %s" text
                                                   (propertize (earwig--fix-rule-help rule)
                                                               'face 'shadow))
                                           text))
                                   (earwig--fix-guesses heard))
                           (list (cons "Type it…" 'type)))
                   (lambda (meant)
                     (earwig-fix-command-as
                      heard (if (eq meant 'type)
                                (read-string (format "\"%s\" meant: " heard) heard)
                              meant))))))

(defun earwig-fix-command-as (heard meant)
  "Learn that the voice command HEARD meant MEANT, then run MEANT.
Offers to learn the corrections for MEANT's command only, for all
commands, or not to; see `earwig-fix-command'."
  (let* ((heard (earwig--command-text heard))
         (reading (or (earwig--reading meant t)
                      (user-error "\"%s\" isn't a command either" (earwig--command-text meant))))
         (meant (earwig--command-text (nth 3 reading)))
         (path (seq-remove #'earwig--candidate-separator
                           (earwig--path (nth 1 reading) (nth 2 reading) 0)))
         (rule (and (= (length path) 1) (earwig--candidate-rule (car path))))
         (found (earwig--fix-pairs (split-string (downcase heard)) (split-string (downcase meant))
                                   (earwig--fix-filled reading)))
         (pairs (car found))
         (skipped (cdr found))
         (note (and skipped
                    (format "; free text isn't learned: Cmd-e corrects %s everywhere"
                            (earwig--fix-describe skipped)))))
    (if (null pairs)
        (progn
          (message "Nothing to learn%s" (or note ""))
          (earwig--fix-run meant))
      (let ((scopes (append
                     (and rule (earwig--fix-reads-p heard meant pairs rule)
                          (list (cons (format "for \"%s\" only" (earwig--fix-rule-help rule)) rule)))
                     (and (earwig--fix-reads-p heard meant pairs nil)
                          (list (cons "for all commands" 'all))))))
        (earwig-choose (format "Learn %s?%s" (earwig--fix-describe pairs)
                               (if scopes "" " It wouldn't make it read as meant."))
                       (append scopes (list (cons "Just run it, don't learn" 'run)))
                       (lambda (scope)
                         (unless (eq scope 'run)
                           (earwig--fix-remember pairs (if (eq scope 'all) nil scope))
                           (message "Learned %s%s" (earwig--fix-describe pairs) (or note "")))
                         (earwig--fix-run meant)))))))

(defun earwig--fix-run (meant)
  "Run the voice command MEANT, now that it's fixed."
  (setq earwig--unread-command nil)
  (earwig-run-command meant))

;;;; Voice commands

(earwig-defcommand earwig-say-fix-command
    ((| (seq "fix" (? "that") "command") "learn command correction"))
  "Teach Earwig what the last command that read as none meant."
  :help "fix [that] command | learn command correction   (teach it the last one misheard)"
  (earwig-fix-command))

(earwig-defcommand earwig-say-fix-command-as
    ((| (seq "fix" (? "that") "command") "learn command correction") (heard earwig-text))
  "Teach Earwig what the command HEARD, as it's misheard, meant."
  :help "fix command COMMAND   (said as it's misheard, to teach it)"
  (earwig-fix-command heard))

(dolist (rule '(earwig-say-fix-command earwig-say-fix-command-as))
  (put rule 'earwig-fix-skip t))

(provide 'earwig-fix)
;;; earwig-fix.el ends here
