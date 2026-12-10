;;; earwig-tutorial.el --- Learn Earwig by voice, step by step  -*- lexical-binding: t; -*-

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

;; `earwig-tutorial' sets up the tutorial, docs/tutorial.md, in a frame
;; of its own: the guide, read-only, in the left window, and notes.org
;; on the right to dictate into, empty but for a comment on what it's
;; for.  It also visits fresh copies of the practice files,
;; docs/tutorial/practice.org and practice.md, which the lessons switch
;; to by voice.  The copies are in a new temporary directory, so nothing
;; done to them matters; running it again starts over with new ones and
;; kills the old buffers without asking, in the tutorial's frame if it's
;; still there.  `earwig-tutorial-reset' starts one buffer over.

;;; Code:

(defconst earwig-tutorial-directory
  (expand-file-name "docs/"
                    (file-name-directory (or load-file-name buffer-file-name
                                             default-directory)))
  "Where the tutorial is: tutorial.md, and the practice files in tutorial/.")

(defconst earwig-tutorial-files '("notes.org" "practice.org" "practice.md")
  "The files the tutorial dictates into, the first shown beside the guide.
Those in tutorial/ are copied; one that isn't there starts empty.  The
first starts with point at its end, below the comment it starts with.")

(defcustom earwig-tutorial-frame-parameters
  '((name . "Earwig tutorial"))
  "Parameters of the frame `earwig-tutorial' makes, as for `make-frame'.
Unless they give its size and position, it's `earwig-tutorial-frame-scale'
of the frame it's started from, centred over it."
  :type '(alist :key-type symbol :value-type sexp)
  :group 'earwig)

(defcustom earwig-tutorial-frame-scale 0.85
  "The tutorial frame's size, a fraction of the frame it's started from.
A little smaller, so the frame behind shows around it, and the tutorial
is plainly a frame of its own."
  :type 'number
  :group 'earwig)

(defvar earwig-tutorial--frame nil
  "The frame of the tutorial's last run.")

(defvar earwig-tutorial--buffers nil
  "The buffers of the tutorial's last run.")

(defvar earwig-tutorial--directory nil
  "The temporary directory of the tutorial's last run.")

(defvar earwig-mode)

(defun earwig-tutorial--frame-parameters ()
  "The parameters of a new tutorial frame, sized and centred on this one."
  (let* ((frame (selected-frame))
         (scale earwig-tutorial-frame-scale)
         (position (frame-position frame))
         (margin (lambda (pixels) (round (* (- 1 scale) pixels 0.5)))))
    ;; `make-frame' takes the first of a parameter, so the user's come first.
    ;; Not fullscreen, which `default-frame-alist' may give, as it would
    ;; override the size.
    (append earwig-tutorial-frame-parameters
            `((fullscreen . nil)
              (width . ,(round (* scale (frame-width frame))))
              (height . ,(round (* scale (frame-height frame))))
              (left . ,(+ (car position) (funcall margin (frame-pixel-width frame))))
              (top . ,(+ (cdr position) (funcall margin (frame-pixel-height frame))))))))

(defun earwig-tutorial--clean-up ()
  "Kill the buffers of the tutorial's last run and delete its copies."
  (dolist (buffer earwig-tutorial--buffers)
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (set-buffer-modified-p nil))
      (kill-buffer buffer)))
  (when (and earwig-tutorial--directory
             (file-directory-p earwig-tutorial--directory))
    (delete-directory earwig-tutorial--directory t))
  (setq earwig-tutorial--buffers nil
        earwig-tutorial--directory nil))

(defun earwig-tutorial--copy (name)
  "Make the tutorial's copy of NAME fresh, and return its file name."
  (let ((source (expand-file-name (concat "tutorial/" name) earwig-tutorial-directory))
        (file (expand-file-name name earwig-tutorial--directory)))
    (if (file-exists-p source)
        (copy-file source file t)
      (write-region "" nil file nil 'silent))
    file))

(defun earwig-tutorial--start (name)
  "Set up the current buffer, the tutorial's copy of NAME, as at the start."
  ;; The practice text has one space after a sentence
  (setq-local sentence-end-double-space nil)
  (when (equal name (car earwig-tutorial-files))
    (goto-char (point-max))))

(defun earwig-tutorial--visit (name)
  "Visit the tutorial's copy of NAME, made fresh, and return its buffer."
  (with-current-buffer (find-file-noselect (earwig-tutorial--copy name))
    (earwig-tutorial--start name)
    (push (current-buffer) earwig-tutorial--buffers)
    (current-buffer)))

;;;###autoload
(defun earwig-tutorial-reset ()
  "Start the tutorial's buffer that's current over, as it was at the start.
For practice.org and practice.md, the practice text, unchanged; notes.org
is emptied but for its comment.  Undo can't take it back."
  (interactive)
  (unless (memq (current-buffer) earwig-tutorial--buffers)
    (user-error "Not a buffer of the tutorial: %s"
                (mapconcat #'buffer-name (seq-filter #'buffer-live-p earwig-tutorial--buffers)
                           ", ")))
  (let ((name (file-name-nondirectory buffer-file-name)))
    (earwig-tutorial--copy name)
    (revert-buffer t t)
    (earwig-tutorial--start name))
  (message "%s is as it was at the start" (buffer-name)))

;;;###autoload
(defun earwig-tutorial ()
  "Start the Earwig tutorial: the guide beside a buffer to dictate into.
It opens in a new frame, `earwig-tutorial-frame-parameters', or the one
of the last run if it's still there.  The guide, docs/tutorial.md,
shows read-only on the left, and notes.org
on the right; practice.org and practice.md are visited too, for the
lessons to switch to.  They're fresh copies in a temporary directory:
running this again starts over, killing the buffers of the last run."
  (interactive)
  (let ((guide (expand-file-name "tutorial.md" earwig-tutorial-directory)))
    (unless (file-exists-p guide)
      (user-error "No tutorial in %s; read it at https://github.com/thndrbrrr/earwig/blob/main/docs/tutorial.md"
                  earwig-tutorial-directory))
    (earwig-tutorial--clean-up)
    (setq earwig-tutorial--directory (make-temp-file "earwig-tutorial-" t))
    (let ((buffers (mapcar #'earwig-tutorial--visit earwig-tutorial-files)))
      (unless (or (frame-live-p earwig-tutorial--frame) noninteractive)
        (setq earwig-tutorial--frame (make-frame (earwig-tutorial--frame-parameters))))
      (when (frame-live-p earwig-tutorial--frame)
        (select-frame-set-input-focus earwig-tutorial--frame))
      (delete-other-windows)
      (switch-to-buffer (find-file-noselect guide))
      (view-mode 1)
      (select-window (split-window-right))
      (switch-to-buffer (car buffers))
      (message "%s"
               (if (bound-and-true-p earwig-mode)
                   "Earwig tutorial: the guide is on the left; start with Lesson 1"
                 "Earwig tutorial: turn Earwig on first, M-x earwig-listen-mode (or M-x earwig-mode for the keys only)")))))

(provide 'earwig-tutorial)
;;; earwig-tutorial.el ends here
