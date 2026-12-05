;;; earwig-choose.el --- Choosing from a list, by voice or by key  -*- lexical-binding: t; -*-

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

;; `earwig-choose' shows a numbered list in a window at the bottom and
;; calls back with what's chosen: one item, or with :multiple, several.
;; It doesn't wait, as a minibuffer prompt would: voice commands run
;; from a timer, and choosing is one of them.
;;
;; While a list is open, these voice commands choose from it:
;;
;;   choose | number N [and N]...   choose N; with several, mark them
;;   check | uncheck | toggle N...  mark, unmark or toggle them
;;   choose | check all             mark all
;;   uncheck all | clear choices    unmark all
;;   done | done choosing           take the marked ones
;;   close choices                  close it, choosing nothing
;;
;; In the list, a digit chooses (or marks) that item, RET the one at
;; point (or, with several, takes the marked ones), SPC or m marks the
;; one at point, a marks all, c unmarks all, q closes.  A click
;; chooses or marks.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'earwig-grammar)

(declare-function earwig-parse-number "earwig-commands" (text &optional whole noerror))
(defvar earwig--stream-dir)

(defface earwig-choose-title '((t :inherit bold))
  "Face of the title of a list to choose from."
  :group 'earwig)

(defface earwig-choose-number '((t :inherit font-lock-constant-face))
  "Face of the numbers of a list to choose from."
  :group 'earwig)

(defface earwig-choose-hint '((t :inherit shadow))
  "Face of the hint under a list to choose from."
  :group 'earwig)

(defconst earwig--choose-buffer "*Earwig choices*"
  "The buffer `earwig-choose' shows its list in.")

(cl-defstruct (earwig--choice (:constructor earwig--choice-make) (:copier nil))
  "A list being chosen from, see `earwig-choose'."
  title items action multiple marked origin-buffer origin-window)

(defvar earwig--choice nil
  "The list being chosen from, an `earwig--choice', or nil.")

;;;; Showing the list

;;;###autoload
(cl-defun earwig-choose (title items action &key multiple)
  "Show ITEMS, numbered, under TITLE, and call ACTION with what's chosen.
ITEMS are strings, or (LABEL . VALUE): LABEL is shown, VALUE passed to
ACTION; a string is its own value.  ACTION is called with the chosen
VALUE, or with MULTIPLE, with the list of those marked, in the order of
ITEMS; in the window and buffer that were current when this was called.
Closing the list without choosing doesn't call it.

Returns at once: the list stays open until something is chosen or it's
closed.  Choosing is by voice, \"choose N\" or \"number N\", or by key,
see `earwig-choose-mode'.  Only one list is open at a time: a new one
replaces the last."
  (unless items
    (user-error "Nothing to choose from"))
  (earwig-choose-close t)
  (setq earwig--choice
        (earwig--choice-make
         :title title
         :items (mapcar (lambda (item) (if (consp item) item (cons item item))) items)
         :action action :multiple multiple
         :origin-buffer (current-buffer) :origin-window (selected-window)))
  (let ((buffer (get-buffer-create earwig--choose-buffer)))
    (with-current-buffer buffer
      (earwig-choose-mode)
      (earwig--choose-render))
    (let ((window (display-buffer buffer '((display-buffer-reuse-window
                                            display-buffer-at-bottom)
                                           (window-height . fit-window-to-buffer)
                                           (preserve-size . (nil . t))))))
      ;; Keys work there; not while dictating, which goes where point is
      (when (and window (not (bound-and-true-p earwig--stream-dir)))
        (select-window window)))
    buffer))

(defun earwig--choose-render ()
  "Draw the list of `earwig--choice' in the current buffer."
  (let* ((choice earwig--choice)
         (inhibit-read-only t)
         (line (line-number-at-pos))
         (items (earwig--choice-items choice))
         (multiple (earwig--choice-multiple choice))
         (width (length (number-to-string (length items)))))
    (erase-buffer)
    (insert (propertize (earwig--choice-title choice) 'face 'earwig-choose-title) "\n")
    (cl-loop for (label . _) in items
             for n from 1
             do (insert (propertize
                         (concat "  "
                                 (propertize (format (format "%%%dd" width) n)
                                             'face 'earwig-choose-number)
                                 (if multiple
                                     (if (memq n (earwig--choice-marked choice)) " [x] " " [ ] ")
                                   "  ")
                                 label)
                         'earwig-choice n 'mouse-face 'highlight
                         'help-echo (if multiple "mouse-1: mark" "mouse-1: choose"))
                        "\n"))
    (insert (propertize
             (if multiple
                 "Say \"check N\" or \"uncheck N\", \"check all\" or \"uncheck all\", \
then \"done\"; \"close choices\" closes."
               "Say \"choose N\" or \"number N\"; \"close choices\" closes.")
             'face 'earwig-choose-hint))
    (goto-char (point-min))
    (forward-line (max 1 (1- line)))
    (unless (get-text-property (point) 'earwig-choice)
      (goto-char (point-min))
      (forward-line 1))))

(defun earwig--choose-update ()
  "Redraw the list after its marks changed."
  (when-let* ((buffer (get-buffer earwig--choose-buffer)))
    (with-current-buffer buffer
      (let ((windows (get-buffer-window-list buffer nil t)))
        (earwig--choose-render)
        (dolist (window windows)
          (set-window-point window (point)))))))

(defun earwig--choose-current ()
  "Return the list being chosen from, or signal that there's none."
  (or (and earwig--choice (get-buffer earwig--choose-buffer) earwig--choice)
      (progn (setq earwig--choice nil)
             (user-error "Nothing to choose from"))))

(defun earwig-choose-open-p (&optional multiple)
  "Non-nil if a list is open to choose from; with MULTIPLE, one to mark."
  (and earwig--choice
       (get-buffer earwig--choose-buffer)
       (or (not multiple) (earwig--choice-multiple earwig--choice))))

;;;; Choosing

(defun earwig-choose-numbers (numbers &optional how)
  "Choose the items NUMBERS, a list, of the open list; they count from 1.
With one to choose, choose the one item; with several, mark them, or
unmark those marked already.  HOW `mark' only marks them, `unmark' only
unmarks them, where several can be chosen."
  (let* ((choice (earwig--choose-current))
         (count (length (earwig--choice-items choice))))
    (dolist (n numbers)
      (unless (and (integerp n) (<= 1 n count))
        (user-error "No choice %s: there are %d" n count)))
    (cond
     ((earwig--choice-multiple choice)
      (dolist (n numbers)
        (let ((marked (memq n (earwig--choice-marked choice))))
          (setf (earwig--choice-marked choice)
                (if (if how (eq how 'unmark) marked)
                    (delq n (earwig--choice-marked choice))
                  (if marked
                      (earwig--choice-marked choice)
                    (cons n (earwig--choice-marked choice)))))))
      (earwig--choose-update))
     ((cdr numbers)
      (user-error "Choose one of them"))
     (t (earwig--choose-finish (list (car numbers)))))))

(defun earwig-choose-all ()
  "Mark all the items of the open list."
  (interactive)
  (let ((choice (earwig--choose-current)))
    (unless (earwig--choice-multiple choice)
      (user-error "Only one can be chosen"))
    (setf (earwig--choice-marked choice)
          (number-sequence 1 (length (earwig--choice-items choice))))
    (earwig--choose-update)))

(defun earwig-choose-clear ()
  "Unmark all the items of the open list."
  (interactive)
  (let ((choice (earwig--choose-current)))
    (unless (earwig--choice-multiple choice)
      (user-error "Only one can be chosen, so none is marked"))
    (setf (earwig--choice-marked choice) nil)
    (earwig--choose-update)))

(defun earwig-choose-done ()
  "Take the marked items of the open list."
  (interactive)
  (let ((choice (earwig--choose-current)))
    (unless (earwig--choice-multiple choice)
      (user-error "Choose one: \"choose N\""))
    (unless (earwig--choice-marked choice)
      (user-error "None marked: \"choose N\" marks it, \"close choices\" closes"))
    (earwig--choose-finish (sort (copy-sequence (earwig--choice-marked choice)) #'<))))

(defun earwig-choose-close (&optional quiet)
  "Close the open list, choosing nothing.
QUIET non-nil, as when a new list replaces it, says nothing."
  (interactive)
  (let ((choice earwig--choice))
    (earwig--choose-close-window)
    (when (and choice (not quiet))
      (message "Nothing chosen"))))

(defun earwig--choose-close-window ()
  "Close the list's window and buffer, and forget the list.
Back to the window it was opened from, if it's there."
  (let ((choice earwig--choice)
        (buffer (get-buffer earwig--choose-buffer)))
    (setq earwig--choice nil)
    (when buffer
      (dolist (window (get-buffer-window-list buffer nil t))
        (quit-restore-window window 'kill))
      (when (buffer-live-p buffer)
        (kill-buffer buffer)))
    (when (and choice (window-live-p (earwig--choice-origin-window choice)))
      (select-window (earwig--choice-origin-window choice)))))

(defun earwig--choose-finish (numbers)
  "Close the list and call its action with the values of the items NUMBERS."
  (let* ((choice earwig--choice)
         (values (mapcar (lambda (n) (cdr (nth (1- n) (earwig--choice-items choice))))
                         numbers))
         (origin (earwig--choice-origin-buffer choice)))
    (earwig--choose-close-window)
    (with-current-buffer (if (buffer-live-p origin) origin (window-buffer))
      (funcall (earwig--choice-action choice)
               (if (earwig--choice-multiple choice) values (car values))))))

;;;; Keys

(defun earwig--choose-at-point ()
  "Return the number of the item at point, or signal that there's none."
  (or (get-text-property (point) 'earwig-choice)
      (user-error "No choice here")))

(defun earwig-choose-digit ()
  "Choose, or mark, the item whose number is the digit typed."
  (interactive)
  (earwig-choose-numbers (list (- last-command-event ?0))))

(defun earwig-choose-this ()
  "Choose the item at point; with several to choose, take the marked ones.
With none marked, the one at point."
  (interactive)
  (let ((choice (earwig--choose-current)))
    (if (and (earwig--choice-multiple choice) (earwig--choice-marked choice))
        (earwig-choose-done)
      (let ((n (earwig--choose-at-point)))
        (if (earwig--choice-multiple choice)
            (earwig--choose-finish (list n))
          (earwig-choose-numbers (list n)))))))

(defun earwig-choose-mark ()
  "Mark the item at point, or unmark it; with one to choose, choose it."
  (interactive)
  (let ((n (earwig--choose-at-point)))
    (earwig-choose-numbers (list n))
    (when (earwig-choose-open-p)
      (forward-line 1)
      (unless (get-text-property (point) 'earwig-choice)
        (forward-line -1)))))

(defun earwig-choose-click (event)
  "Choose, or mark, the item clicked on, at EVENT."
  (interactive "e")
  (let ((pos (event-start event)))
    (with-current-buffer (window-buffer (posn-window pos))
      (let ((n (get-text-property (posn-point pos) 'earwig-choice)))
        (when n
          (earwig-choose-numbers (list n)))))))

(defun earwig-choose-next ()
  "Go to the next item."
  (interactive)
  (forward-line 1)
  (unless (get-text-property (point) 'earwig-choice)
    (forward-line -1)))

(defun earwig-choose-previous ()
  "Go to the previous item."
  (interactive)
  (forward-line -1)
  (unless (get-text-property (point) 'earwig-choice)
    (forward-line 1)))

(defvar-keymap earwig-choose-mode-map
  :doc "Keys of the list `earwig-choose' shows."
  :parent special-mode-map
  "1" #'earwig-choose-digit "2" #'earwig-choose-digit "3" #'earwig-choose-digit
  "4" #'earwig-choose-digit "5" #'earwig-choose-digit "6" #'earwig-choose-digit
  "7" #'earwig-choose-digit "8" #'earwig-choose-digit "9" #'earwig-choose-digit
  "RET" #'earwig-choose-this
  "SPC" #'earwig-choose-mark
  "m" #'earwig-choose-mark
  "a" #'earwig-choose-all
  "c" #'earwig-choose-clear
  "q" #'earwig-choose-close
  "n" #'earwig-choose-next
  "p" #'earwig-choose-previous
  "<mouse-1>" #'earwig-choose-click
  "<mouse-2>" #'earwig-choose-click)

(define-derived-mode earwig-choose-mode special-mode "Earwig-Choose"
  "Mode of the list `earwig-choose' shows.
A digit chooses that item, or marks it when several can be chosen; RET
chooses the one at point, or takes the marked ones; SPC or m marks the
one at point, a marks all, c unmarks all; q closes, choosing nothing.

\\{earwig-choose-mode-map}"
  (setq truncate-lines t
        buffer-undo-list t)
  (add-hook 'kill-buffer-hook (lambda () (setq earwig--choice nil)) nil t))

;;;; Voice commands

(defconst earwig--choose-sound-alikes '(("to" . 2) ("too" . 2) ("for" . 4) ("won" . 1))
  "Words heard for numbers when choosing, as \"choose to\".")

(defun earwig--choose-parse-numbers (words)
  "Return the numbers WORDS say, a list of strings, for \"choose N and N\".
Each word is a number of its own, as \"one\" or \"3\", but for tens
and units together, as \"twenty one\"; \"and\" goes between them.
Signal a `user-error' if a word isn't a number."
  (let (numbers)
    (while words
      (let* ((word (downcase (pop words)))
             (n (or (cdr (assoc word earwig--choose-sound-alikes))
                    (and (not (equal word "and"))
                         (or (earwig-parse-number word t t)
                             (user-error "Not a number: \"%s\"" word))))))
        (when n
          ;; "twenty one"
          (when-let* (((and (memq n '(20 30 40 50 60 70 80 90))
                            (not (string-match-p "[0-9]" word))
                            words
                            (not (string-match-p "[0-9]" (car words)))))
                      (unit (earwig-parse-number (car words) t t))
                      ((< 0 unit 10)))
            (pop words)
            (setq n (+ n unit)))
          (push n numbers))))
    (or (nreverse numbers) (user-error "No number to choose"))))

(phony-defun earwig--choice-numbers ((words (+ word)))
  "Numbers to choose, as \"2\", \"one and three\", \"twenty one\"."
  :interactive nil
  (earwig--choose-parse-numbers words))

(put 'earwig--choice-numbers 'earwig-free 'closed)

(earwig-defcommand earwig-say-choose ((| "choose" "number") (numbers earwig--choice-numbers))
  "Choose the items NUMBERS of the open list, or mark them."
  :help "choose | number N [and N]...   (from a list: choose it, or mark several)"
  :check (earwig-choose-open-p)
  (earwig-choose-numbers numbers))

(earwig-defcommand earwig-say-choose-mark
    ((how (| "check" "uncheck" "toggle")) (numbers earwig--choice-numbers))
  "Mark, unmark or toggle (HOW) the items NUMBERS of the open list."
  :help "check | uncheck | toggle N [and N]...   (from a list to mark several in)"
  :check (earwig-choose-open-p t)
  (earwig-choose-numbers numbers (pcase how ("check" 'mark) ("uncheck" 'unmark))))

(earwig-defcommand earwig-say-choose-all ((| "choose" "check") "all")
  "Mark all the items of the open list."
  :help "choose | check all   (from a list to mark several in)"
  :check (earwig-choose-open-p t)
  (earwig-choose-all))

(earwig-defcommand earwig-say-choose-clear
    ((| "uncheck all" (seq "clear" (? "the") "choices") "choose none"))
  "Unmark all the items of the open list."
  :help "uncheck all | clear choices   (from a list: unmark all)"
  :check (earwig-choose-open-p t)
  (earwig-choose-clear))

(earwig-defcommand earwig-say-choose-done ((| "done" "done choosing"))
  "Take the marked items of the open list."
  :help "done [choosing]   (from a list: take the marked ones)"
  :check (earwig-choose-open-p t)
  (earwig-choose-done))

(earwig-defcommand earwig-say-choose-close ("close" (? "the") "choices")
  "Close the open list, choosing nothing."
  :help "close choices   (from a list: choose nothing)"
  :check (earwig-choose-open-p)
  (earwig--choose-current)
  (earwig-choose-close))

(dolist (rule '(earwig-say-choose earwig-say-choose-mark earwig-say-choose-all earwig-say-choose-clear
                earwig-say-choose-done earwig-say-choose-close))
  (put rule 'earwig-fix-skip t))

(provide 'earwig-choose)
;;; earwig-choose.el ends here
