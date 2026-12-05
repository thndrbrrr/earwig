;;; earwig-stream.el --- Dictation transcribed while you speak  -*- lexical-binding: t; -*-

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

;; With `earwig-streaming', dictation is transcribed in segments
;; instead of when it stops.  The recorder (sox, or Pincer, see
;; `earwig-recorder') records continuously; every so often
;; the new audio is measured in 30 ms frames against the background
;; noise, and at each pause of `earwig-dictation-pause' seconds after
;; speech, the audio up to the middle of the pause is sent to the speech
;; server as a segment and inserted while you keep talking.  When
;; recording stops, whatever is left is sent too, so nothing is lost even
;; if no pause was found.  Each segment is cleaned up like a whole
;; dictation, and corrections spanning two segments are applied across
;; the join.  Commands, and dictation without streaming, are recorded
;; in one piece instead (earwig.el).
;;
;; Segments go where point is, in the selected window, so clicking
;; elsewhere or a command that moves point takes the dictation along.
;; The segment being spoken ends where point moved: what was said before
;; still goes where it was said, where its provisional text shows, and
;; what's said after goes to point.
;; A command given while dictating (`earwig-wake-word-commands'), or
;; dictation moving on, ends the dictation so far: it's one undo step.
;; \"scratch that\" takes back less, only the last segment: what was
;; said since the last pause.
;;
;; A segment whose provisional text starts with a wake word is such a
;; command: once complete, it ends at `earwig-command-pause' and runs as
;; that text has it, without being transcribed again
;; (`earwig-wake-word-commands-end-at-pause').  With Pincer recording and
;; listening (earwig-pincer.el), its wake word needs no pause before it
;; (`earwig-stream-wake'): the segment being spoken becomes a command,
;; cut from the dictation before at a short pause, if there was one.
;; Its text is split at the wake word: what's before goes in as
;; dictation, and the rest is a command, which ends at the command
;; pauses (`earwig--stream-commands').  Either way the command is a segment of
;; the same recording, in the same queue, so the dictation said before
;; it is in before it runs.
;;
;; Speech is told from the noise in one of two ways.  While Pincer
;; records with its voice activity detector (VAD), on unless it's
;; started with --no-vad, Pincer says where speech starts and ends
;; (`earwig--vad-spans'), so music, TV or a fan don't count as speech,
;; and the silence before and after the speech in a segment isn't sent
;; (`earwig-vad-margin').  Otherwise, as with sox, speech is told by how
;; loud a sound is and how long it lasts (`earwig-stream-speech-ratio',
;; `earwig-stream-speech-onset').  Either way clicks and knocks neither
;; start a segment nor keep one from ending, and audio without speech
;; isn't sent to the server.
;;
;; While you talk, the part since the last pause is transcribed about
;; every second too, if there was speech since the last time, and less
;; often while the server is slow (`earwig-stream-provisional-share'),
;; and shown as provisional text, in
;; `earwig-provisional', where the segment will go, and with
;; `earwig-provisional-command' too when it starts with a wake word.
;; An icon leads it, where it goes, as in the mode line: a red dot,
;; `earwig-recording-icon', or for a command a blue triangle,
;; `earwig-command-icon', in place of the wake word, and between the
;; commands, where it takes the place of `earwig-chain-words' (that one
;; is `earwig-provisional-chain-mark').
;; It's not in the buffer; the segment's final transcription replaces
;; it.  In dictation started with a tap, a key pressed while it shows
;; flushes it: it goes in as the segment's final text, before what the
;; key does (`earwig-stream-flush-on-key'), and what's said after it is
;; a new segment.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'earwig-platform)
(require 'earwig-server)
(require 'earwig-cleanup)
(require 'earwig-log)

(defgroup earwig-stream nil
  "Dictation transcribed while you speak."
  :group 'earwig
  :prefix "earwig-stream-")

(defcustom earwig-streaming t
  "Non-nil to transcribe dictation segment by segment while recording.
nil to transcribe it in one piece when it stops."
  :type 'boolean)

(defcustom earwig-dictation-pause 1.5
  "Seconds of silence that end a stretch of dictation.
What you said up to the pause is transcribed and goes in while you
keep talking.  Shorter puts text in sooner, but more of your pauses
in the middle of a sentence end up as a full stop."
  :type 'number
  :group 'earwig)

(defcustom earwig-dictation-silence-timeout 120
  "Seconds without speech after which dictation stops by itself.
As long as you keep talking, it goes on, however long.  Speech is told
from the background noise as for the pauses: by Pincer's VAD while it
records (`earwig-vad-min-score'), so background sound doesn't keep
dictation going, and otherwise by its level, see
`earwig-stream-speech-ratio'.  Not while a push-to-talk key is held.
nil to stop dictation only with its key or by voice.  Dictation
without streaming stops at `earwig-recording-timeout' instead."
  :type '(choice (const :tag "Only with the key or by voice" nil) number)
  :group 'earwig)

(defcustom earwig-wake-word-commands-end-at-pause t
  "Non-nil for a command given while dictating to run as soon as it's complete.
After `earwig-command-pause', as heard while you said it.  nil to
have it end like dictation, after `earwig-dictation-pause', and be
transcribed once more before it runs: a little slower, but heard
more carefully.  Not in hands-free mode with Pincer recording
\(`earwig-listen-mode'): there, a command given while dictating
always runs as soon as it's complete."
  :type 'boolean
  :group 'earwig)

(defcustom earwig-wake-word-keeps-provisional-text t
  "Non-nil to keep the dictation as shown when the wake word interrupts it.
In hands-free mode (`earwig-listen-mode', with Pincer recording),
saying the wake word while dictating ends the dictation there.  What
you said before it goes in as its provisional text shows it, as long
as that covers all of it, instead of being transcribed again.  That
spares the speech server some work.  nil to always have it
transcribed again."
  :type 'boolean
  :group 'earwig)

(defcustom earwig-repeated-wake-word 'next-command
  "What saying the wake word again during a voice command does.
In hands-free mode (`earwig-listen-mode'), while dictating with Pincer
recording.
`next-command': the command said so far runs if it's complete, and
what you say after the wake word is the next command.  If it isn't
complete, it's dropped, so you start over.
`start-over': the command said so far is always dropped."
  :type '(choice (const :tag "Run it if complete, then the next command" next-command)
                 (const :tag "Drop it and start over" start-over))
  :group 'earwig)

(defcustom earwig-stream-speech-ratio 3.0
  "How many times louder than the background noise counts as speech.
Relative rather than absolute, as microphones differ a lot in level;
lower it if pauses are found in the middle of quiet speech, raise it if
background noise keeps segments from ending.  While sox records, or
Pincer without its VAD (--no-vad); with it, Pincer tells speech, see
`earwig-vad-min-score'."
  :type 'number)

(defcustom earwig-stream-speech-onset 0.15
  "Seconds a sound must stay loud to count as speech.
See `earwig-stream-speech-ratio'; not with Pincer's VAD, which has an
onset of its own (--vad-onset).  Clicks, knocks and keys typed are
shorter, so they neither start a segment nor keep one from ending,
which spares the speech server transcribing them.  It only decides
whether there is speech: the audio before it is still sent with it.
Lower it if short words said on their own are missed."
  :type 'number)

(defcustom earwig-stream-noise-floor 10
  "Least background noise level assumed, as the RMS of 16-bit samples.
Speech must be `earwig-stream-speech-ratio' times louder than the
background noise, or than this if that is quieter.  Microphones with
noise suppression record near-silence between words, against which the
faintest sound would count as speech.  Also for
`earwig-command-pause'.  Not with Pincer's VAD."
  :type 'number)

(defcustom earwig-vad-min-score 0.5
  "Least mean score of speech Pincer's VAD tells, from 0 to 1, to count.
While Pincer records with its voice activity detector, it says where
speech starts and ends, and how sure it was of it as the mean of its
scores.  Speech scoring less counts as noise: it neither keeps a
segment or command from ending, nor keeps dictation from stopping for
silence, nor is a segment of it alone sent to the server.  Until it
ends, speech counts, as its mean isn't known yet.  The log
\(`earwig-log') shows each `speech-end' with its mean.  nil to count
all of it."
  :type '(choice (const :tag "All speech" nil) number)
  :group 'earwig)

(defcustom earwig-vad-margin 0.3
  "Seconds of audio kept before and after the speech in a segment.
While Pincer records with its VAD, the silence before the first
speech of a segment and after its last isn't sent to the speech server,
which then has less to transcribe, but this much is, so the sounds
that begin and end words aren't cut.  nil to send segments whole."
  :type '(choice (const :tag "Whole segments" nil) number)
  :group 'earwig)

;; Shared with earwig.el
(defvar earwig-input-device)
(defvar earwig--audio-flowing)
(defvar earwig--record-start)
(defvar earwig--last-dictation)
(defvar earwig-wake-word-commands)
(defvar earwig-wake-words)
(defvar earwig-recording-icon)
(defvar earwig--command-heard)
(defvar earwig-command-icon)
(defvar earwig-command-pause)
(defvar earwig-unfinished-command-pause)
(declare-function earwig--command-complete-p "earwig" (text))
(declare-function earwig--act-on-command "earwig" (command target))
(declare-function earwig--log-transcription "earwig" (raw result))
(declare-function earwig--split-at-wake-word "earwig-commands" (text))
(declare-function earwig--process-text "earwig" (text target pos))
(declare-function earwig--run-commands-after-dictation "earwig" (target))
(declare-function earwig--literal-wake-word-regexp "earwig-commands" ())
(declare-function earwig--terminal-p "earwig" (buffer))
(declare-function earwig--follow-point "earwig" (marker))
(declare-function earwig--evil-stepped-back-p "earwig" (pos target))
(declare-function earwig--drop-end-punctuation "earwig" (pos))
(declare-function earwig--strip-wake-word "earwig-commands" (text))
(declare-function earwig-find-commands "earwig-grammar" (text))
(declare-function earwig--command-text "earwig-grammar" (text))
(declare-function earwig--no-command "earwig-grammar" (text &optional buffer))
(declare-function earwig--command-shown "earwig-grammar" (text &optional quote))
(declare-function earwig--command-parts "earwig-grammar" (text))
(declare-function earwig--strip-cancel-word "earwig-commands" (text))
(declare-function earwig--recorder-filter "earwig" (proc output))
(declare-function earwig--show-phase "earwig" (phase))
(declare-function earwig--send-to-terminal "earwig" (text))
(declare-function earwig-insert-parts "earwig-structure" (parts pos))
(declare-function earwig--recorder "earwig" ())
(declare-function earwig-pincer-record "earwig-pincer"
                  (file format sentinel &optional from timeout))

(defcustom earwig-stream-provisional t
  "Non-nil to show provisional text for the segment being spoken."
  :type 'boolean)

(defcustom earwig-stream-provisional-interval 1.0
  "Least seconds between the starts of two provisional transcriptions.
They're further apart while the server is slow, see
`earwig-stream-provisional-share'."
  :type 'number)

(defcustom earwig-stream-provisional-share 0.5
  "Most of the speech server's time provisional transcriptions may take.
From 0 to 1: at 0.5, a pass that took 1.5 s is followed by the next
one no sooner than 3 s after it started.  Each pass transcribes the
segment from its start, so passes take longer as it grows; without
this, a slow server would transcribe back to back, keeping the CPU
busy for as long as you speak.  1 for no limit beyond
`earwig-stream-provisional-interval'."
  :type 'number)

(defcustom earwig-stream-flush-on-key t
  "Non-nil for a key pressed while provisional text shows to put it in.
The provisional text goes in as the segment's final text, then the key
does what it does, as typing after it.  Only in dictation started with
a tap, not pushed to talk, and not for the voice keys, mouse events, or
a command said after a wake word.  A key in
`earwig-stream-flush-punctuation' replaces the period or comma the text
ends with."
  :type 'boolean)

(defcustom earwig-stream-flush-punctuation ".,:;!?…—–-"
  "Keys that replace the period or comma dictation ends with.
Typing \",\" after \"Hello there.\" gives \"Hello there,\": right after
the last dictation, as long as it's as it went in, streamed or not,
and after the provisional text a key flushes (see
`earwig-stream-flush-on-key').  With `earwig-mode'; \"\" for none."
  :type 'string)

(defcustom earwig-stream-max-segment 15
  "Seconds after which a segment without a pause is cut anyway.
At the quietest moment of its last 1.5 s, so provisional transcriptions,
which grow with the segment, stay quick."
  :type '(choice (const :tag "No limit" nil) number))

(defface earwig-provisional '((t :inherit shadow :slant italic))
  "Face for provisional text, until the segment's final transcription."
  :group 'earwig-stream)

(defface earwig-provisional-command '((t))
  "Face for provisional text of a command given while dictating.
That's text starting with one of `earwig-wake-words', with
`earwig-wake-word-commands'; on top of `earwig-provisional'.  While
this sets no color, the text has that of CMD in the mode line,
`earwig-mode-line-command' (blue by default)."
  :group 'earwig-stream)

(defcustom earwig-provisional-command-display 'buffer
  "Where provisional text of a command given while dictating shows.
`buffer' where the dictation goes, as provisional text of dictation
does; `echo-area' in the echo area, below the minibuffer prompt's
place, as a command given with a command key does, leaving the
dictation in the buffer as it is.  See `earwig-wake-word-commands'."
  :type '(choice (const :tag "In the buffer" buffer)
                 (const :tag "In the echo area" echo-area))
  :group 'earwig-stream)

(defcustom earwig-provisional-icons t
  "Non-nil for an icon before provisional text, where it goes.
The one before REC in the mode line, `earwig-recording-icon', or for
a command given while dictating, the one before CMD,
`earwig-command-icon', in place of the wake word.  See
`earwig-wake-word-commands'."
  :type 'boolean
  :group 'earwig-stream)

(defcustom earwig-provisional-chain-mark nil
  "Mark between the commands in provisional text of a command.
As in \"▶ select last sentence ▶ cut that\", where it also takes the
place of `earwig-chain-words'.  nil for `earwig-command-icon'.  In the
color of `earwig-mode-line-command'."
  :type '(choice (const :tag "The command icon" nil) string)
  :group 'earwig-stream)

(defconst earwig--stream-frame-bytes 960
  "Bytes in a 30 ms frame of the 16 kHz, 16-bit mono recording.")

(defvar earwig--stream-input nil
  "Input arguments for sox instead of the microphone, e.g. (\"in.wav\"), for testing.")

(defvar earwig--stream-process nil
  "The recorder: sox's process, or the one standing for Pincer's recording.")
(defvar earwig--stream-dir nil "Directory with the recording and its segments.")
(defvar earwig--stream-read 0 "Bytes of the recording measured so far.")
(defvar earwig--stream-segment-start 0 "Byte offset where the current segment starts.")
(defvar earwig--stream-speech nil "Non-nil once the current segment has speech.")
(defvar earwig--stream-quiet 0 "Frames without speech since the last speech.")
(defvar earwig--stream-loud 0
  "Loud frames in a row, up to the last; speech once there are enough.
See `earwig-stream-speech-onset'.")
(defvar earwig--stream-speech-end 0 "Byte offset where the last speech frame ends.")
(defvar earwig--stream-levels nil "Recent frame levels, newest first, for the noise.")
(defvar earwig--stream-count 0 "Number of segments cut so far.")
(defvar earwig--stream-queue nil
  "Segments waiting to be transcribed, as (FILE . START).
START is the byte offset where the segment starts in the recording.")
(defvar earwig--stream-sent-from nil
  "Where the audio sent of each segment file starts, as (FILE . BYTE).
Later than where the segment starts with silence trimmed off, see
`earwig--stream-trim'; for the log.")
(defvar earwig--stream-curl nil
  "The transcription request in flight, until its text has been acted on.
Not just until its process exits: Emacs may read the output of several
finished requests at once, and run their callbacks in any order.")
(defvar earwig--stream-timer nil "Timer measuring the new audio.")
(defvar earwig--stream-target nil "Marker where the next segment goes; advances.")
(defvar earwig--stream-join nil "Marker where the last segment was inserted.")
(defvar earwig--stream-moves nil
  "Where point moved to, for segments spoken after it did.
Each is (START . MARKER): the segments from byte START on go to MARKER,
once the ones spoken before point moved are in.")
(defvar earwig--stream-change-group nil
  "Change group making the dictation so far one undo step, once it has text.")
(defvar earwig--stream-overlay nil "Overlay showing the provisional text.")
(defvar earwig--stream-echo nil
  "The provisional text shown in the echo area, if any.")
(defvar earwig--stream-provisional-for nil
  "Byte offset of the segment the provisional text shown is for, if any.")
(defvar earwig--stream-provisional-time 0 "When the last provisional pass started.")
(defvar earwig--stream-provisional-end 0 "Byte offset the last provisional pass reached.")
(defvar earwig--stream-provisional-duration 0 "Seconds the last provisional pass took.")
(defvar earwig--stream-provisional-raw nil
  "The transcription of the provisional text shown, and the byte offset it reaches.
As (RAW . END), for `earwig--stream-flush'.")
(defvar earwig--stream-pushed-to-talk nil
  "Non-nil if the streaming dictation is pushed to talk, its key held.
Set by earwig-hold.el once it tells the hold from a tap.")
(defvar earwig--stream-silence-stopped nil
  "Non-nil once the dictation is being stopped for silence.
See `earwig-dictation-silence-timeout'.")
(defvar earwig--stream-flushed nil
  "Byte offsets of the segments flushed, whose final text is dropped.")
(defvar earwig--stream-heard nil
  "Segments queued with their text already, as (START . RAW).
Their entry in `earwig--stream-queue' has no file: they aren't sent to
the server, but go in as RAW in their turn.")
(defvar earwig--stream-commands nil
  "Segments started by Pincer's wake word, as (START . KIND).
START is the byte offset where the segment starts.  KIND is `command'
for a command, `if-complete' for one that runs only if it's complete
and `drop' for one that never runs, as the wake word was said again
during it (`earwig-repeated-wake-word').  What was said before the wake
word in it goes in as dictation either way.  See `earwig-stream-wake'.")

(defvar earwig--stream-wake-gap 0.2
  "Least seconds of quiet before the wake word that the dictation is cut at.
See `earwig--stream-wake-cut'.")

(defvar earwig--stream-wake-length 0.4
  "Seconds before where Pincer heard the wake word that it may have begun.
It's heard as it ends: \"Zelda\" said by `say' takes about 0.45 s and
was heard within 0.1 s of its end.  A pause to cut the dictation at
must end this long before, so a pause inside the wake word isn't one.")

(defun earwig-stream-recording-p ()
  "Non-nil while a streaming dictation is recording."
  (process-live-p earwig--stream-process))

(defun earwig-stream-transcribing-p ()
  "Non-nil while segments of a stopped streaming dictation are transcribed."
  (and (not (earwig-stream-recording-p)) earwig--stream-dir t))

;;;; Recording

(defun earwig--stream-raw ()
  "The raw recording: 16 kHz, signed 16-bit, mono samples."
  (expand-file-name "audio.raw" earwig--stream-dir))

(defun earwig--stream-command ()
  "Return the sox command recording to `earwig--stream-raw'."
  `(,@(earwig--sox-program) "-S" "-V1" "--buffer" "1920"
    ,@(or earwig--stream-input (earwig--sox-input-args))
    "-t" "raw" "-r" "16000" "-c" "1" "-b" "16" "-e" "signed-integer"
    ,(earwig--stream-raw)))

(defun earwig-stream-start ()
  "Start a streaming dictation into the current buffer at point."
  (setq earwig--stream-dir (make-temp-file "earwig-stream-" t)
        earwig--stream-read 0
        earwig--stream-segment-start 0
        earwig--stream-speech nil
        earwig--stream-quiet 0
        earwig--stream-loud 0
        earwig--stream-speech-end 0
        earwig--stream-levels nil
        earwig--stream-count 0
        earwig--stream-queue nil
        earwig--stream-sent-from nil
        earwig--stream-curl nil
        earwig--stream-target (copy-marker (point) t)
        earwig--stream-join nil
        earwig--stream-moves nil
        earwig--stream-change-group nil
        earwig--stream-overlay nil
        earwig--stream-provisional-for nil
        earwig--stream-provisional-time 0
        earwig--stream-provisional-end 0
        earwig--stream-provisional-duration 0
        earwig--stream-provisional-raw nil
        earwig--stream-echo nil
        earwig--command-heard nil
        earwig--stream-flushed nil
        earwig--stream-heard nil
        earwig--stream-commands nil
        earwig--stream-pushed-to-talk nil
        earwig--stream-silence-stopped nil
        earwig--audio-flowing nil
        earwig--record-start (current-time))
  (setq earwig--stream-process
        (if (eq (earwig--recorder) 'pincer)
            (earwig-pincer-record (earwig--stream-raw) 'raw #'earwig--stream-recorder-sentinel)
          (let ((process-adaptive-read-buffering nil))
            (make-process :name "earwig-stream"
                          :command (earwig--stream-command)
                          :buffer (generate-new-buffer " *earwig-stream-sox*")
                          :connection-type 'pipe
                          :noquery t
                          :filter #'earwig--recorder-filter
                          :sentinel #'earwig--stream-recorder-sentinel))))
  (earwig--log "record" "streaming dictation starts, recording through %s%s, into %s at %d"
               (earwig--recorder)
               (if (earwig--stream-vad-p) ", speech told by its VAD" "")
               (current-buffer) (point))
  (setq earwig--stream-timer (run-at-time 0.2 0.2 #'earwig--stream-measure))
  (add-hook 'pre-command-hook #'earwig--stream-flush-on-key)
  (add-hook 'post-command-hook #'earwig--stream-point-moved)
  (earwig--show-phase 'recording))

(defun earwig-stream-stop ()
  "Stop recording; the audio not transcribed yet is, and inserted."
  (when (earwig-stream-recording-p)
    (earwig--stop-recorder earwig--stream-process)))

(defun earwig--stream-recorder-sentinel (proc event)
  "Send the rest of the recording once its recorder PROC exited with EVENT."
  (unless (process-live-p proc)
    (earwig--log "record" "streaming dictation stopped recording (%s) @%s"
                 (string-trim event) (earwig--log-seconds earwig--stream-read))
    (cancel-timer earwig--stream-timer)
    (unless (earwig--recorder-stopped-p event proc)
      (message "Recording failed (%s): %s" (string-trim event)
               (with-current-buffer (process-buffer proc) (string-trim (buffer-string)))))
    (kill-buffer (process-buffer proc))
    (if earwig--stream-dir
        (progn
          (earwig--show-phase 'transcribing)
          (earwig--stream-measure t))
      (earwig--show-phase nil))))

;;;; Speech told by Pincer's VAD

;; While Pincer records with its VAD, the process standing for the
;; recording has the property `earwig-vad', and `earwig-speech' holds
;; the speech Pincer has told in it (earwig-pincer.el).  Where speech
;; ends is known only once Pincer's hangover has passed after it;
;; until then it's going on, up to whatever audio is measured.  So what
;; follows is told anew from them each time, rather than frame by
;; frame, and a pause is counted from where the speech ended.

(defun earwig--vad-p (proc)
  "Non-nil if Pincer's VAD tells the speech in the recording PROC stands for."
  (and (processp proc) (process-get proc 'earwig-vad) t))

(defun earwig--vad-spans (proc)
  "Return the speech Pincer's VAD told in the recording PROC stands for.
As a list of (FROM TO MEAN), newest first: bytes of the recording,
FROM perhaps before its start, TO nil while it's going on, and MEAN the
mean score, nil while it isn't known.  Without the speech whose MEAN is
below `earwig-vad-min-score'."
  (seq-remove (lambda (span)
                (and earwig-vad-min-score (nth 2 span) (< (nth 2 span) earwig-vad-min-score)))
              (and (processp proc) (process-get proc 'earwig-speech))))

(defun earwig--vad-speech-end (spans pos)
  "Return where the last of the speech SPANS before byte POS ends, or 0.
Speech going on at POS ends there.  See `earwig--vad-spans'."
  (let ((end 0))
    (dolist (span spans end)
      (when (< (car span) pos)
        (setq end (max end (min pos (or (nth 1 span) pos))))))))

(defun earwig--vad-speech-between (spans beg end)
  "Non-nil if any of the speech SPANS is between bytes BEG and END."
  (seq-some (lambda (span)
              (and (< (car span) end)
                   (or (null (nth 1 span)) (> (nth 1 span) beg))))
            spans))

(defun earwig--even (pos)
  "Return byte POS of the recording, at the start of its sample."
  (* 2 (floor pos 2)))

(defun earwig--vad-gap (spans beg end)
  "Return the middle of the longest stretch without speech from BEG to END.
In the speech SPANS; nil if there's none of a 30 ms frame at least."
  (let ((pos beg)
        (best nil)
        (longest (1- earwig--stream-frame-bytes)))
    (cl-flet ((gap (gap-end)
                (when (> (- gap-end pos) longest)
                  (setq longest (- gap-end pos)
                        best (earwig--even (/ (+ pos gap-end) 2))))))
      (dolist (span (sort (seq-filter (lambda (span)
                                        (earwig--vad-speech-between (list span) beg end))
                                      spans)
                          (lambda (a b) (< (car a) (car b)))))
        (gap (min end (car span)))
        (setq pos (max pos (if (nth 1 span) (min end (nth 1 span)) end))))
      (gap end))
    best))

(defun earwig--stream-vad-p ()
  "Non-nil if Pincer's VAD tells the speech in the streaming dictation."
  (earwig--vad-p earwig--stream-process))

(defun earwig--stream-vad-frame (spans frame-end)
  "Tell from Pincer's VAD whether there's speech up to byte FRAME-END.
SPANS is the speech it told, see `earwig--vad-spans'.  As
`earwig--stream-frame' does from levels: whether the segment has
speech, where the last speech ends, and the quiet since."
  (setq earwig--stream-speech-end (earwig--vad-speech-end spans frame-end)
        earwig--stream-speech (and (earwig--vad-speech-between
                                    spans earwig--stream-segment-start frame-end)
                                   t)
        earwig--stream-quiet (max 0 (/ (- frame-end (max earwig--stream-speech-end
                                                         earwig--stream-segment-start))
                                       earwig--stream-frame-bytes))))

(defun earwig--stream-trim (beg end)
  "Return (BEG . END), the audio of a segment to send, less silence.
With Pincer's VAD, from `earwig-vad-margin' seconds before the first
speech in it to as long after the last; as it is otherwise."
  (let ((spans (and earwig-vad-margin
                    (earwig--stream-vad-p)
                    (seq-filter (lambda (span) (earwig--vad-speech-between (list span) beg end))
                                (earwig--vad-spans earwig--stream-process))))
        (margin (* 2 (round (* (or earwig-vad-margin 0) 16000)))))
    (if (null spans)
        (cons beg end)
      (cons (max beg (earwig--even (- (apply #'min (mapcar #'car spans)) margin)))
            (if (seq-some (lambda (span) (null (nth 1 span))) spans)
                end
              (min end (earwig--even (+ (apply #'max (mapcar #'cadr spans)) margin))))))))

;;;; Finding the pauses

(defun earwig--frame-level (bytes start)
  "Return the RMS level of the 30 ms frame in BYTES at START."
  (let ((sum 0))
    (cl-loop for i from start below (+ start earwig--stream-frame-bytes) by 2
             do (let ((sample (logior (aref bytes i) (ash (aref bytes (1+ i)) 8))))
                  (when (>= sample 32768)
                    (setq sample (- sample 65536)))
                  (setq sum (+ sum (* sample sample)))))
    (sqrt (/ sum (/ earwig--stream-frame-bytes 2.0)))))

(defun earwig--stream-noise (&optional levels)
  "Return the background noise level: the quietest tenth of recent frames.
Those of the streaming dictation, or LEVELS; no less than
`earwig-stream-noise-floor'.  Nil until there are enough frames to tell."
  (when (>= (length (or levels earwig--stream-levels)) 10)
    (let ((levels (sort (copy-sequence (or levels earwig--stream-levels)) #'<)))
      (max earwig-stream-noise-floor (nth (/ (length levels) 10) levels)))))

(defun earwig--stream-onset-frames ()
  "Return how many loud frames in a row are speech.
See `earwig-stream-speech-onset'."
  (max 1 (round (/ earwig-stream-speech-onset 0.03))))

(defun earwig--stream-frame (level noise frame-end)
  "Tell whether the frame of LEVEL ending at byte FRAME-END is speech.
Against the background NOISE level.  It is once it's been loud long
enough (`earwig-stream-speech-onset'): the segment then has speech,
and the quiet since speech starts over."
  (if (and noise (> level (* earwig-stream-speech-ratio noise)))
      (cl-incf earwig--stream-loud)
    (setq earwig--stream-loud 0))
  (if (>= earwig--stream-loud (earwig--stream-onset-frames))
      (setq earwig--stream-speech t
            earwig--stream-quiet 0
            earwig--stream-speech-end frame-end)
    (cl-incf earwig--stream-quiet)))

(defun earwig--stream-measure (&optional final)
  "Measure the audio recorded since last time, cutting segments at pauses.
With FINAL, also send the rest of the recording as the last segment."
  (when earwig--stream-dir
    (let* ((raw (earwig--stream-raw))
           (size (or (file-attribute-size (file-attributes raw)) 0))
           (end (- size (mod size earwig--stream-frame-bytes)))
           (pause-frames (round (/ earwig-dictation-pause 0.03))))
      (when (> end earwig--stream-read)
        (let* ((vad (earwig--stream-vad-p))
               (spans (and vad (earwig--vad-spans earwig--stream-process)))
               ;; Pincer's VAD needs no levels
               (bytes (unless vad
                        (with-temp-buffer
                          (set-buffer-multibyte nil)
                          (insert-file-contents-literally raw nil earwig--stream-read end)
                          (buffer-string)))))
          (cl-loop for frame-end from (+ earwig--stream-read earwig--stream-frame-bytes) to end
                   by earwig--stream-frame-bytes
                   do (progn
                        (if vad
                            (earwig--stream-vad-frame spans frame-end)
                          (let ((level (earwig--frame-level
                                        bytes (- frame-end earwig--stream-read
                                                 earwig--stream-frame-bytes)))
                                (noise (earwig--stream-noise)))
                            (push level earwig--stream-levels)
                            ;; About ten seconds of history
                            (when (> (length earwig--stream-levels) 330)
                              (setq earwig--stream-levels (butlast earwig--stream-levels)))
                            (earwig--stream-frame level noise frame-end)))
                        (cond
                         ;; A command after Pincer's wake word ends by
                         ;; the command pauses only
                         ((earwig--stream-command-segment-p)
                          (earwig--stream-end-command frame-end t))
                         ;; One found by its wake word, sooner if it's
                         ;; complete
                         ((earwig--stream-end-command frame-end nil))
                         ((and earwig--stream-speech
                               (>= earwig--stream-quiet pause-frames))
                          ;; Cut in the middle of the pause
                          (earwig--stream-cut (- frame-end (* (/ earwig--stream-quiet 2)
                                                                earwig--stream-frame-bytes))
                                              nil "at a pause"))
                         ((and earwig-stream-max-segment
                               (> (- frame-end earwig--stream-segment-start)
                                  (* earwig-stream-max-segment 32000)))
                          (if earwig--stream-speech
                              (progn
                                (earwig--stream-cut (earwig--stream-quietest frame-end)
                                                    nil "at the longest segment")
                                ;; Cut in the middle of speech
                                (setq earwig--stream-speech t))
                            ;; Nothing said: not worth transcribing.  The
                            ;; last half second stays, as speech may be
                            ;; starting in it.
                            (progn
                              (earwig--log "segment" "dropped %s: no speech"
                                           (earwig--log-range earwig--stream-segment-start
                                                              (- frame-end 16000)))
                              (setq earwig--stream-segment-start (- frame-end 16000))))))))
          (setq earwig--stream-read end)))
      ;; The rest is sent if it has speech; noise alone makes Orukeet
      ;; invent text.  If no segment was cut at all, it's sent anyway, so
      ;; a short dictation isn't lost even when the speech wasn't told
      ;; from the noise.
      (when (and final
                 (> (- end earwig--stream-segment-start) 6400)
                 (or earwig--stream-speech (zerop earwig--stream-count)))
        (earwig--stream-cut end nil "as recording stopped"))
      ;; Before sending, so a segment cut where point moved goes now
      (unless final
        (earwig--stream-follow-point))
      (earwig--stream-next)
      (unless final
        (earwig--stream-maybe-provisional end)
        (earwig--stream-stop-if-silent)))))

(defun earwig--stream-stop-if-silent ()
  "Stop the dictation if nothing has been said for a while.
For `earwig-dictation-silence-timeout' seconds of the recording, since
the last speech, or since it started."
  (when (and earwig-dictation-silence-timeout
             (not earwig--stream-silence-stopped)
             (not earwig--stream-pushed-to-talk)
             (earwig-stream-recording-p)
             (>= (- earwig--stream-read earwig--stream-speech-end)
                 (* earwig-dictation-silence-timeout 32000)))
    (setq earwig--stream-silence-stopped t)
    (earwig--log "record" "streaming dictation stops: nothing said since @%s"
                 (earwig--log-seconds earwig--stream-speech-end))
    (message "Dictation stopped: nothing said for %s s" earwig-dictation-silence-timeout)
    (earwig-stream-stop)))

(defun earwig--stream-quietest (frame-end &optional frames)
  "Return the middle of the quietest frame in the 1.5 s up to FRAME-END.
With FRAMES, in that many frames up to it instead.  With Pincer's VAD,
the middle of the longest stretch without speech in them, if there's
one; otherwise their levels are measured now."
  (let ((frames (or frames 50)))
    (or (and (earwig--stream-vad-p)
             (earwig--vad-gap (earwig--vad-spans earwig--stream-process)
                              (max 0 (- frame-end (* frames earwig--stream-frame-bytes)))
                              frame-end))
        (let* ((recent (if (earwig--stream-vad-p)
                           (earwig--stream-levels-to frame-end frames)
                         (seq-take earwig--stream-levels frames)))
               (index (cl-position (apply #'min recent) recent)))
          (- frame-end (* index earwig--stream-frame-bytes) (/ earwig--stream-frame-bytes 2))))))

(defun earwig--stream-levels-to (frame-end frames)
  "Return the levels of the FRAMES frames up to byte FRAME-END, newest first.
Measured from the recording now, for Pincer's VAD, which needs none
otherwise.  Fewer if the recording starts later."
  (let* ((count (max 1 (min frames (/ frame-end earwig--stream-frame-bytes))))
         (beg (- frame-end (* count earwig--stream-frame-bytes)))
         (bytes (with-temp-buffer
                  (set-buffer-multibyte nil)
                  (insert-file-contents-literally (earwig--stream-raw) nil beg frame-end)
                  (buffer-string))))
    (nreverse (cl-loop for offset from 0 below (length bytes) by earwig--stream-frame-bytes
                       collect (earwig--frame-level bytes offset)))))

(defun earwig--le-bytes (number count)
  "Return NUMBER as COUNT little-endian bytes."
  (apply #'unibyte-string
         (cl-loop for i below count collect (logand (ash number (* -8 i)) 255))))

(defun earwig--wav-header (length)
  "Return the WAV header for LENGTH bytes of 16 kHz, 16-bit mono samples."
  (concat "RIFF" (earwig--le-bytes (+ 36 length) 4) "WAVEfmt "
          (earwig--le-bytes 16 4) (earwig--le-bytes 1 2) (earwig--le-bytes 1 2)
          (earwig--le-bytes 16000 4) (earwig--le-bytes 32000 4)
          (earwig--le-bytes 2 2) (earwig--le-bytes 16 2)
          "data" (earwig--le-bytes length 4)))

(defun earwig--stream-write-wav (file beg end)
  "Write the recording from byte BEG to END to FILE as a WAV file."
  (let ((length (- end beg)))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (insert (earwig--wav-header length))
      (goto-char (point-max))
      (insert-file-contents-literally (earwig--stream-raw) nil beg end)
      (let ((coding-system-for-write 'no-conversion))
        (write-region nil nil file nil 'silent)))))

(defun earwig--stream-cut (end &optional raw why)
  "Queue the recording from the current segment start to END as a segment.
With RAW, it's transcribed already, as RAW: it isn't sent to the
server, but goes in as RAW in its turn.  WHY says why it's cut, for
the log (`earwig-log')."
  (let* ((start earwig--stream-segment-start)
         (file (expand-file-name (format "segment%03d.wav" (cl-incf earwig--stream-count))
                                 earwig--stream-dir))
         (sent (unless raw (earwig--stream-trim start end))))
    (earwig--log "segment" "cut %s %s%s, %s%s"
                 (earwig--log-range start end) (or why "")
                 (if (assoc start earwig--stream-commands)
                     " (a command after the wake word)" "")
                 (if (earwig--stream-vad-p)
                     "speech told by Pincer's VAD"
                   (format "noise %s"
                           (let ((noise (earwig--stream-noise)))
                             (if noise (round noise) "unknown"))))
                 (cond (raw (format ", kept as heard: %S" raw))
                       ((equal sent (cons start end)) "")
                       (t (format ", sent %s" (earwig--log-range (car sent) (cdr sent))))))
    (if raw
        (setq file nil
              earwig--stream-heard (cons (cons start raw) earwig--stream-heard))
      (earwig--stream-write-wav file (car sent) (cdr sent))
      (push (cons file (car sent)) earwig--stream-sent-from))
    (setq earwig--stream-queue (append earwig--stream-queue (list (cons file start)))
          earwig--stream-segment-start end
          earwig--stream-speech nil
          earwig--stream-quiet 0)))

;;;; Transcribing

(defun earwig--stream-request (file callback &optional label)
  "Send FILE to the server; call CALLBACK with success and output when done.
LABEL says what it is, for the log.  FILE is deleted then.  Only one
request runs at a time, as the server takes one at a time, and the
segments go in in order: the next one is only sent once CALLBACK has
run for this one."
  (let (request)
    (setq request
          (earwig-server-transcribe file (lambda (ok output)
                                           (when (eq earwig--stream-curl request)
                                             (setq earwig--stream-curl nil))
                                           (when (file-exists-p file)
                                             (delete-file file))
                                           (funcall callback ok output))
                                    label)
          earwig--stream-curl request)))

(defun earwig--stream-next ()
  "Send the next queued segment, or finish once everything is inserted."
  (unless earwig--stream-curl
    (pcase-let* ((entry (pop earwig--stream-queue))
                 (`(,file . ,start) entry)
                 ;; The audio sent, for the log
                 (from (or (cdr (assoc file earwig--stream-sent-from)) start)))
      (setq earwig--stream-sent-from (assoc-delete-all file earwig--stream-sent-from))
      (cond
       ;; Transcribed already
       ((and entry (null file))
        (let ((raw (cdr (assoc start earwig--stream-heard))))
          (setq earwig--stream-heard (assoc-delete-all start earwig--stream-heard))
          (earwig--stream-transcribed t raw start)))
       ;; Too short to hold a word
       ((and file (< (file-attribute-size (file-attributes file)) (+ 44 3200)))
        (earwig--log "segment" "dropped %s: too short to hold a word"
                     (earwig--log-range from (+ from (file-attribute-size (file-attributes file))
                                                -44)))
        (delete-file file)
        (setq earwig--stream-commands (assoc-delete-all start earwig--stream-commands))
        (earwig--stream-provisional-done start)
        (earwig--stream-next))
       (file
        (earwig--stream-request
         file (lambda (ok output) (earwig--stream-transcribed ok output start))
         (format "segment %s" (earwig--log-range
                               from (+ from (file-attribute-size (file-attributes file)) -44)))))
       ((and (not (earwig-stream-recording-p)) earwig--stream-dir)
        (earwig--stream-finish))))))

(defun earwig--stream-transcribed (ok output start)
  "Insert OUTPUT for the segment at byte START if OK, then send the next one."
  (condition-case err
      (let ((kind (cdr (assoc start earwig--stream-commands))))
        (setq earwig--stream-commands (assoc-delete-all start earwig--stream-commands))
        (cond
         ((memql start earwig--stream-flushed)
          (earwig--log "heard" "@%s dropped, as a key put its provisional text in"
                       (earwig--log-seconds start))
          (setq earwig--stream-flushed (delq start earwig--stream-flushed)))
         ((not ok)
          (message "Transcription failed: %s" output))
         (kind
          (earwig--stream-woken-transcribed output start kind))
         ;; Not a dash or dot written for silence
         ((earwig-heard-words-p output)
          (earwig--stream-insert output start))))
    (error (message "Inserting dictation failed: %s" (error-message-string err))))
  (earwig--stream-provisional-done start)
  (earwig--stream-next))

;;;; Provisional text

(defun earwig--stream-maybe-provisional (end)
  "Transcribe the segment being spoken, up to byte END, if it's time to."
  (let ((buffer (and earwig--stream-target (marker-buffer earwig--stream-target))))
    (when (and earwig-stream-provisional
               (earwig-stream-recording-p)
               (not earwig--stream-curl)
               (null earwig--stream-queue)
               earwig--stream-speech
               buffer
               (not (buffer-local-value 'buffer-read-only buffer))
               ;; Half a second of it, grown by a tenth since the last pass
               (>= (- end earwig--stream-segment-start) 16000)
               (>= (- end (max earwig--stream-provisional-end earwig--stream-segment-start))
                   3200)
               ;; with speech since then, not only the pause after it
               (> earwig--stream-speech-end
                  (max earwig--stream-provisional-end earwig--stream-segment-start))
               (or
                ;; A pause begins after a command: what's said up to it
                ;; is transcribed now, to tell whether it's complete
                (and (>= earwig--stream-quiet 10) (earwig--stream-in-command-p))
                (>= (- (float-time) earwig--stream-provisional-time)
                    (max earwig-stream-provisional-interval
                         (/ earwig--stream-provisional-duration
                            (max earwig-stream-provisional-share 0.01))))))
      (let ((file (expand-file-name "provisional.wav" earwig--stream-dir))
            (start earwig--stream-segment-start))
        (pcase-let ((`(,beg . ,stop) (earwig--stream-trim start end)))
          (earwig--stream-write-wav file beg stop))
        (setq earwig--stream-provisional-time (float-time)
              earwig--stream-provisional-end end)
        (earwig--stream-request
         file (lambda (ok output)
                (setq earwig--stream-provisional-duration
                      (- (float-time) earwig--stream-provisional-time))
                (when ok
                  (earwig--stream-show-provisional output start end))
                (earwig--stream-next))
         (format "provisional %s" (earwig--log-range start end)))))))

(defun earwig--stream-show-provisional (raw start &optional end)
  "Show the transcription RAW of the segment at byte START as provisional text.
In the buffer as an overlay where the segment will go; for a terminal,
or a command with `earwig-provisional-command-display' set to
`echo-area', in the echo area.  RAW is of the audio up to byte END."
  ;; A dash or dot written for silence is nothing
  (unless (earwig-heard-words-p raw)
    (setq raw ""))
  ;; Only for the segment being spoken or one waiting for its final text
  (when (and earwig--stream-dir earwig--stream-target
             (or (= start earwig--stream-segment-start)
                 (rassoc start earwig--stream-queue)))
    ;; Where the segment will go, which is where point was when it was spoken
    (earwig--stream-move-on start)
    (let* ((target earwig--stream-target)
           (buffer (marker-buffer target))
           (clean (earwig-clean raw))
           ;; After Pincer's wake word: what's said before it is dictation,
           ;; and all of it, while no command is told in it (yet)
           (split (and (assoc start earwig--stream-commands)
                       (or (earwig--stream-woken-split clean) (cons clean ""))))
           (face (if split
                     (earwig--provisional-command-face)
                   (earwig--provisional-face clean)))
           (command (cond
                     (split (earwig--provisional-command-text (or (cdr split) "") t))
                     ((not (eq face 'earwig-provisional))
                      (earwig--provisional-command-text clean))))
           (terminal (and buffer (earwig--terminal-p buffer)))
           (echo (or terminal
                     (and command (eq earwig-provisional-command-display 'echo-area))))
           (pos (and buffer (marker-position target)))
           (text (and buffer
                      (or command
                          (earwig-apply-format clean terminal (unless terminal buffer) pos))))
           ;; The dictation before Pincer's wake word, shown before it
           (before (and split buffer (not terminal) (earwig-heard-words-p (car split))
                        (earwig--provisional-propertize
                         (earwig--provisional-mark
                          (earwig-fit-to-context
                           (earwig-apply-format (car split) nil buffer pos) buffer pos)
                          nil)
                         'earwig-provisional))))
      ;; A command shows its mark before anything follows the wake word
      (unless (or (null buffer) (and (not command) (string-empty-p text)))
        (setq earwig--stream-provisional-for start
              earwig--stream-provisional-raw (cons raw end))
        (earwig--stream-command-heard (and command t))
        (if echo
            (progn
              (when (overlayp earwig--stream-overlay)
                (overlay-put earwig--stream-overlay 'before-string before))
              (earwig--stream-echo (earwig--provisional-propertize
                                    (earwig--provisional-mark text command) face)))
          (earwig--stream-echo nil)
          (setq text (earwig--provisional-mark
                      (if command
                          (with-current-buffer buffer
                            (if (and (not before) (memq (char-before target) '(nil ?\s ?\t ?\n)))
                                text
                              (concat " " text)))
                        (earwig-fit-to-context text buffer pos))
                      command))
          (unless (overlayp earwig--stream-overlay)
            ;; Advancing, so it stays after final text inserted at it
            (setq earwig--stream-overlay (make-overlay target target buffer t t)))
          (move-overlay earwig--stream-overlay target target buffer)
          (overlay-put earwig--stream-overlay 'before-string
                       (concat before (earwig--provisional-propertize text face))))))))

(defun earwig--provisional-propertize (text face)
  "Return TEXT with FACE, below the face of its mark."
  (add-face-text-property 0 (length text) face t text)
  text)

(defun earwig--provisional-face (text)
  "Return the face for the provisional TEXT, cleaned up.
With `earwig-provisional-command' if it's a command given while
dictating, and the color of `earwig-mode-line-command' unless that
face sets one."
  ;; The space lets a wake word with nothing after it yet match
  (if (and earwig-wake-word-commands (earwig--strip-wake-word (concat text " ")))
      (earwig--provisional-command-face)
    'earwig-provisional))

(defun earwig--provisional-command-face ()
  "Return the face for provisional text of a command.
`earwig-provisional-command' on top of `earwig-provisional', in the
color of `earwig-mode-line-command' unless the first sets one."
  (let ((color (face-foreground 'earwig-mode-line-command nil t)))
    `(earwig-provisional-command
      ,@(and color `((:foreground ,color)))
      earwig-provisional)))

(defun earwig--provisional-command-text (text &optional bare)
  "Return the provisional TEXT of a command, cleaned up, as it shows.
That's without the wake word; with BARE, TEXT is a command said with a
command key, which needs none, but loses one said by habit too.
`earwig-provisional-chain-mark' goes between the commands, in place of
`earwig-chain-words', and what isn't (yet) a command is in
`earwig-provisional', grey.  When TEXT ends with one of
`earwig-cancel-words', the commands are struck through before it."
  (let* ((rest (string-trim (or (earwig--strip-wake-word (concat text " "))
                                (if bare text ""))))
         (cancel (earwig--strip-cancel-word rest))
         (rest (if cancel (string-trim (car cancel)) rest))
         (mark (propertize (or earwig-provisional-chain-mark earwig-command-icon)
                           'face 'earwig-mode-line-command))
         (parts (earwig--command-parts rest)))
    (let ((shown (mapconcat #'identity
                            (append (car parts)
                                    (and (cdr parts)
                                         (list (propertize (cdr parts) 'face 'earwig-provisional))))
                            (concat " " mark " "))))
      (if (not cancel)
          shown
        (add-face-text-property 0 (length shown) '(:strike-through t) nil shown)
        (concat shown (if (string-empty-p shown) "" " ")
                (propertize (downcase (cdr cancel)) 'face 'earwig-mode-line-command))))))

(defun earwig--provisional-mark (text command)
  "Return the provisional TEXT with its icon, after any leading space.
The icon is `earwig-command-icon' if COMMAND is non-nil, otherwise
`earwig-recording-icon'; none without `earwig-provisional-icons'."
  (let ((mark (and earwig-provisional-icons
                   (if command earwig-command-icon earwig-recording-icon))))
    (if (or (null mark) (string-empty-p mark))
        text
      (string-match "\\`[ \t\n]*" text)
      (concat (match-string 0 text)
              (propertize mark 'face (if command 'earwig-mode-line-command
                                       'earwig-mode-line-recording))
              (if (= (match-end 0) (length text)) "" " ")
              (substring text (match-end 0))))))

(defun earwig--stream-echo (text)
  "Show TEXT in the echo area as provisional text; with nil, clear it.
Clearing leaves a message shown since alone."
  (if text
      (let ((message-log-max nil))
        (message "%s" text)
        (setq earwig--stream-echo text))
    (when (and earwig--stream-echo (equal (current-message) earwig--stream-echo))
      (message nil))
    (setq earwig--stream-echo nil)))

(defun earwig--stream-command-heard (heard)
  "Show CMD in the mode line if HEARD, otherwise REC.
For a command given while dictating, see `earwig--command-heard'."
  (unless (eq heard earwig--command-heard)
    (setq earwig--command-heard heard)
    (force-mode-line-update t)))

(defun earwig--stream-provisional-done (start)
  "The segment at byte START has its final text: drop its provisional text."
  (when (and start (eql start earwig--stream-provisional-for))
    (setq earwig--stream-provisional-for nil
          earwig--stream-provisional-raw nil)
    ;; Unless it's a command, which shows CMD until it has run, or one
    ;; after Pincer's wake word is being said
    (unless (or (eq earwig--command-heard 'running) (earwig--stream-command-segment-p))
      (earwig--stream-command-heard nil))
    (when (overlayp earwig--stream-overlay)
      (overlay-put earwig--stream-overlay 'before-string nil))
    (earwig--stream-echo nil)))

;;;; Flushing provisional text

(defun earwig--stream-flush-on-key ()
  "Flush the provisional text before the command of a key pressed.
For `pre-command-hook', while streaming.  See `earwig-stream-flush-on-key'."
  (when (and (not earwig--stream-pushed-to-talk)
             (not (consp last-input-event))
             (not (memq this-command '(earwig-voice-key earwig-dictate earwig-command))))
    ;; An error here would take the function off the hook
    (condition-case err
        (earwig--stream-flush (and (characterp last-command-event) last-command-event))
      (error (message "Flushing dictation failed: %s" (error-message-string err))))))

(defun earwig--stream-restart-segment (end)
  "Start the segment being spoken anew at byte END.
Whether the audio from END on, measured already, has speech, and how
long it's been quiet since, is told from the levels measured."
  (let* ((frames (/ (max 0 (- earwig--stream-read end)) earwig--stream-frame-bytes))
         (recent (seq-take earwig--stream-levels frames))
         (noise (earwig--stream-noise)))
    (setq earwig--stream-segment-start end
          earwig--stream-speech nil
          earwig--stream-quiet 0
          earwig--stream-loud 0)
    (if (earwig--stream-vad-p)
        (earwig--stream-vad-frame (earwig--vad-spans earwig--stream-process)
                                  (max end earwig--stream-read))
      ;; Oldest first, as they were measured
      (cl-loop for level in (reverse recent)
               for i downfrom (1- (length recent))
               do (earwig--stream-frame level noise
                                        (- earwig--stream-read
                                           (* i earwig--stream-frame-bytes)))))))

(defun earwig--stream-flush (&optional key)
  "Insert the provisional text shown as its segment's final text.
KEY is the character of the key that flushed it, if any; one in
`earwig-stream-flush-punctuation' replaces the period or comma it ends with.
Only in the buffer it shows in, when that's current, and not for a
command said after a wake word.  The audio the provisional text was
transcribed from is done with: a segment queued is dropped, one in
flight has its final text dropped when it comes, and the one being
spoken starts anew where the provisional text ends.  It ends the
dictation so far, as what's typed next is no part of it."
  (pcase-let ((start earwig--stream-provisional-for)
              (`(,raw . ,end) earwig--stream-provisional-raw)
              (overlay earwig--stream-overlay))
    (when (and earwig-stream-flush-on-key
               earwig--stream-dir start raw
               (overlayp overlay)
               (overlay-get overlay 'before-string)
               (eq (overlay-buffer overlay) (current-buffer))
               (not (assoc start earwig--stream-commands))
               (not (and earwig-wake-word-commands
                         (earwig--strip-wake-word (concat (earwig-clean raw) " ")))))
      (let ((queued (rassoc start earwig--stream-queue)))
        (cond
         ((and (= start earwig--stream-segment-start) (earwig-stream-recording-p))
          (earwig--stream-restart-segment (or end earwig--stream-read)))
         (queued
          (setq earwig--stream-queue (delq queued earwig--stream-queue)
                earwig--stream-heard (assoc-delete-all start earwig--stream-heard))
          (when (and (car queued) (file-exists-p (car queued)))
            (delete-file (car queued))))
         (t
          (push start earwig--stream-flushed))))
      (earwig--log "heard" "@%s put in by a key as its provisional text shows: %S"
                   (earwig--log-seconds start) raw)
      (earwig--stream-insert raw start)
      ;; Where the key types, which may be elsewhere if point moved
      (when (and key (seq-contains-p earwig-stream-flush-punctuation key))
        (earwig--drop-end-punctuation (point)))
      (earwig--stream-provisional-done start)
      (earwig--stream-break)
      (earwig--stream-next))))

;;;; Commands while dictating

(defvar earwig--command-place nil
  "Marker where the voice command being acted on was started, or nil.
Where the dictation was, or point, when it began to be said.  It runs
there, so a click while it was said doesn't move it
(`earwig--run-command-in').  Bound by `earwig--with-command-place'
while a transcription is acted on; the first command run from it takes
it, and the next ones run where that leaves point.")

(defmacro earwig--with-command-place (place &rest body)
  "Run BODY with `earwig--command-place' a copy of the marker PLACE.
Freed afterwards, unless a command took it.  PLACE may be nil."
  (declare (indent 1) (debug t))
  (let ((var (make-symbol "place")))
    `(let* ((,var ,place)
            (earwig--command-place (and ,var (copy-marker ,var))))
       (unwind-protect (progn ,@body)
         (when earwig--command-place
           (set-marker earwig--command-place nil))))))

(defun earwig--stream-command-segment-p ()
  "Non-nil if the segment being spoken is a command after Pincer's wake word."
  (and (assoc earwig--stream-segment-start earwig--stream-commands) t))

(defun earwig--stream-in-command-p ()
  "Non-nil if the segment being spoken is a command that ends at a command pause.
After Pincer's wake word, or with `earwig-wake-word-commands-end-at-pause',
one its provisional text shows starts with a wake word."
  (or (earwig--stream-command-segment-p)
      (and earwig-wake-word-commands-end-at-pause
           earwig-wake-word-commands
           (eql earwig--stream-provisional-for earwig--stream-segment-start)
           (eq earwig--command-heard t))))

(defvar earwig--stream-heard-cache nil
  "((RAW . WOKEN) . COMPLETE) for `earwig--stream-heard-command'.")

(defun earwig--stream-heard-command (woken)
  "Return the command being said as its provisional text has it, if complete.
That's the transcription, if it covers all the speech of the segment
being spoken, and it's a complete command (`earwig--command-complete-p').
WOKEN non-nil means the segment is a command after Pincer's wake word;
otherwise it must start with a wake word."
  (pcase-let ((`(,raw . ,end) earwig--stream-provisional-raw))
    (when (and raw end
               (eql earwig--stream-provisional-for earwig--stream-segment-start)
               (>= end earwig--stream-speech-end))
      ;; Parsed once for each transcription, not for each frame
      (unless (equal (car earwig--stream-heard-cache) (cons raw woken))
        (setq earwig--stream-heard-cache
              (cons (cons raw woken)
                    (let* ((clean (earwig-clean raw))
                           (command
                            (if woken
                                ;; The last, if the wake word was said again
                                (car (last (earwig--split-at-wake-words
                                            (or (cdr (or (earwig--stream-woken-split clean)
                                                         (cons "" clean)))
                                                ""))))
                              (and earwig-wake-word-commands
                                   (earwig--strip-wake-word clean)))))
                      (and command (earwig--command-complete-p command))))))
      (and (cdr earwig--stream-heard-cache) raw))))

(defun earwig--stream-end-command (frame-end woken)
  "End the command being said at the pause up to FRAME-END, if it's time to.
Return non-nil if it ended.  WOKEN non-nil means it's a command after
Pincer's wake word: it ends after `earwig-command-pause' once
complete, and after `earwig-unfinished-command-pause' otherwise.
Without, a segment starting with a wake word ends after
`earwig-command-pause' once complete, with
`earwig-wake-word-commands-end-at-pause'; otherwise it's left to end
as dictation does.  Either way, a complete command runs as heard,
without being transcribed again."
  (when (if woken
            ;; Even if nothing was told from the noise after the wake word
            t
          (and earwig--stream-speech (earwig--stream-in-command-p)))
    (let* ((quiet (* earwig--stream-quiet 0.03))
           ;; In the middle of the pause
           (cut (- frame-end (* (/ earwig--stream-quiet 2) earwig--stream-frame-bytes)))
           (heard (and (>= quiet earwig-command-pause)
                       (earwig--stream-heard-command woken))))
      (cond
       (heard
        (earwig--stream-cut cut heard (format "as a complete command, after %.2fs of quiet"
                                              quiet))
        t)
       ((and woken earwig-unfinished-command-pause
             (>= quiet earwig-unfinished-command-pause))
        (earwig--stream-cut cut nil (format "as an unfinished command, after %.2fs of quiet"
                                            quiet))
        t)))))

(defun earwig--stream-loud-between (beg end &optional frames)
  "Non-nil if there was speech between bytes BEG and END, as measured.
That's FRAMES loud frames in a row, by default
`earwig-stream-speech-onset''s worth; with 1, any loud frame.  Also
non-nil when that can't be told, as the levels kept don't reach back
to BEG.  With Pincer's VAD, speech it told, whatever FRAMES."
  (let ((noise (earwig--stream-noise))
        (frames (or frames (earwig--stream-onset-frames)))
        (run 0)
        (oldest earwig--stream-read))
    (if (earwig--stream-vad-p)
        (and (earwig--vad-speech-between (earwig--vad-spans earwig--stream-process) beg end)
             t)
      (or (null noise)
          (cl-loop for level in earwig--stream-levels
                   for frame-end downfrom earwig--stream-read by earwig--stream-frame-bytes
                   while (> frame-end beg)
                   do (setq oldest (- frame-end earwig--stream-frame-bytes))
                   thereis (when (< oldest end)
                             (if (> level (* earwig-stream-speech-ratio noise))
                                 (>= (cl-incf run) frames)
                               (setq run 0)
                               nil)))
          (> oldest beg)))))

(defun earwig--stream-wake-cut (pos &optional speech)
  "Return where to cut the dictation for the wake word Pincer heard at byte POS.
In the middle of the last pause before it, of `earwig--stream-wake-gap'
seconds of quiet at least, ending `earwig--stream-wake-length' seconds
before POS.  Without one in the segment being spoken, at its start: the
whole segment is then the command, and its text is split at the wake
word (`earwig--stream-woken-split').  Not in the middle of speech, as
Orukeet transcribes both halves of a word cut in two badly, and the
wake word with them.  With Pincer's VAD, in the middle of the pause
before the speech the wake word is in, which starts at SPEECH, as
Pincer says (`earwig--stream-vad-wake-cut')."
  (let ((noise (earwig--stream-noise))
        (limit (- pos (* 2 (round (* earwig--stream-wake-length 16000)))))
        (gap (* 2 (round (* earwig--stream-wake-gap 16000))))
        (start earwig--stream-segment-start))
    (cond
     ((earwig--stream-vad-p)
      (earwig--stream-vad-wake-cut pos speech))
     ((null noise)
      start)
     (t
      (catch 'cut
        (let ((frame-end earwig--stream-read)
              (quiet-end nil))
          (dolist (level earwig--stream-levels)
            (let ((frame-start (- frame-end earwig--stream-frame-bytes)))
              ;; Quiet back to the segment's start: nothing said before
              (when (< frame-start start)
                (throw 'cut start))
              (if (and (<= frame-end limit)
                       (<= level (* earwig-stream-speech-ratio noise)))
                  (unless quiet-end
                    (setq quiet-end frame-end))
                (when (and quiet-end (>= (- quiet-end frame-end) gap))
                  (throw 'cut (/ (+ frame-end quiet-end) 2)))
                (setq quiet-end nil))
              (setq frame-end frame-start)))
          start))))))

(defun earwig--stream-vad-wake-cut (pos speech)
  "Return where to cut the dictation for the wake word heard at byte POS.
With Pincer's VAD: in the middle of the pause before the speech the
wake word is in, which starts at byte SPEECH, as Pincer says; nil to
find it in the speech it told, going on at POS or ended up to half a
second before.  At the start of the segment being spoken if that speech
began before it: what was said before the wake word, without a pause,
is then split from the command by its text."
  (let* ((spans (earwig--vad-spans earwig--stream-process))
         (start earwig--stream-segment-start)
         (from (or speech
                   (car (seq-find (lambda (span)
                                    (and (< (car span) pos)
                                         (or (null (nth 1 span))
                                             (>= (nth 1 span) (- pos 16000)))))
                                  spans))
                   (- pos (* 2 (round (* earwig--stream-wake-length 16000))))))
         ;; Where the speech before it ends
         (before (seq-reduce (lambda (before span)
                               (if (and (nth 1 span) (<= (nth 1 span) from))
                                   (max before (nth 1 span))
                                 before))
                             spans start)))
    (if (<= from start)
        start
      (earwig--even (/ (+ before from) 2)))))

(defun earwig-stream-wake (pos &optional speech)
  "Pincer heard its wake word at byte POS of the recording: a command starts.
The segment being spoken becomes a command (see
`earwig--stream-commands'), which ends at a command pause
(`earwig--stream-end-command') rather than at the next pause of
dictation.  If there's a short pause before the wake word, it's cut
there first (`earwig--stream-wake-cut'): the part before is dictation,
and goes in before the command runs, as its provisional text if
`earwig-wake-word-keeps-provisional-text' and that covers all of it.
Otherwise what's said before the wake word goes in as dictation once
the command's text is in (`earwig--stream-woken-split').  Said during a
command, the wake word starts the next one, see
`earwig-repeated-wake-word'.  SPEECH is where the speech the wake word
is in starts, as Pincer's VAD tells it, if it does."
  (when (and earwig--stream-dir (earwig-stream-recording-p))
    ;; Have the levels up to where it was heard
    (earwig--stream-measure)
    (let* ((start earwig--stream-segment-start)
           (cut (earwig--stream-wake-cut pos speech))
           (command (or (earwig--stream-command-segment-p)
                        (and (eql earwig--stream-provisional-for start)
                             (eq earwig--command-heard t)))))
      (earwig--log "wake" "@%s, the segment being spoken from @%s%s, measured to @%s: %s"
                   (earwig--log-seconds pos) (earwig--log-seconds start)
                   (if command ", a command already" "")
                   (earwig--log-seconds earwig--stream-read)
                   (cond ((= cut start) "no pause before it, the whole segment is the command")
                         ((not (earwig--stream-loud-between start cut))
                          (format "nothing said before it, the command starts @%s"
                                  (earwig--log-seconds cut)))
                         (t (format "cut at the pause @%s" (earwig--log-seconds cut)))))
      (when (> cut start)
        (if (not (earwig--stream-loud-between start cut))
            ;; Nothing said before it: its provisional text is of what's
            ;; said from the cut on, so it stays, as the command's, and
            ;; the dictation in it shows before the command's mark
            (progn
              (setq earwig--stream-commands (assoc-delete-all start earwig--stream-commands))
              (if (eql earwig--stream-provisional-for start)
                  (setq earwig--stream-provisional-for cut)
                (earwig--stream-provisional-done start)))
          (when command
            (setf (alist-get start earwig--stream-commands)
                  (if (eq earwig-repeated-wake-word 'start-over) 'drop 'if-complete)))
          (earwig--stream-cut
           cut
           (pcase-let ((`(,raw . ,end) earwig--stream-provisional-raw))
             ;; As shown, if that's all that was said before the cut
             (and raw end
                  (or command earwig-wake-word-keeps-provisional-text)
                  (eql earwig--stream-provisional-for start)
                  (<= end cut)
                  (not (earwig--stream-loud-between end cut 1))
                  raw))
           (if command
               (format "before the wake word, said again: the command before it %s"
                       (if (eq earwig-repeated-wake-word 'start-over)
                           "is dropped" "runs if complete"))
             "before the wake word")))
        (earwig--stream-restart-segment cut))
      (setf (alist-get earwig--stream-segment-start earwig--stream-commands) 'command)
      (earwig--stream-next)
      ;; The command's mark shows, after what's said before it in the
      ;; segment; unless the provisional text of the dictation cut off
      ;; before it does, until that's in
      (cond
       ((eql earwig--stream-provisional-for earwig--stream-segment-start)
        (pcase-let ((`(,raw . ,end) earwig--stream-provisional-raw))
          (earwig--stream-show-provisional raw earwig--stream-segment-start end)))
       ((null earwig--stream-provisional-for)
        (earwig--stream-show-provisional "" earwig--stream-segment-start))
       (t
        (earwig--stream-command-heard t))))))

(defun earwig--stream-woken-split (text)
  "Return (BEFORE . COMMAND) for TEXT, said around Pincer's wake word, or nil.
Split at the wake word (`earwig--split-at-wake-word'), or, when it
isn't transcribed as one of `earwig-wake-words', where the commands
TEXT ends with begin (`earwig--split-at-command').  BEFORE is dictation;
a comma it ends with, put there for the wake word, is a period.  If the
wake word is only after `earwig-literal-word', all of TEXT is dictation,
and COMMAND is nil."
  (let ((split (or (earwig--split-at-wake-word text)
                   ;; Only "literal Zelda": all dictation
                   (and (let ((case-fold-search t))
                          (string-match-p (earwig--literal-wake-word-regexp) text))
                        (cons text nil))
                   (earwig--split-at-command text))))
    (when split
      (cons (replace-regexp-in-string "[,;:]+\\'" "." (string-trim-right (car split)))
            (cdr split)))))

(defun earwig--split-at-command (text)
  "Return (BEFORE . COMMAND), TEXT split where the commands it ends with begin.
COMMAND is the longest end of TEXT, in whole words, that reads as voice
commands, perhaps cancelled; nil if none does.  BEFORE is the rest,
less the words it ends with if they sound like one of
`earwig-wake-words' (`earwig--sound-key'): Orukeet may hear \"Zelda\"
as \"sell the\"."
  (let* ((words (split-string text "[ \t\n]+" t))
         (n (length words)))
    (cl-loop for i from (max 0 (- n 30)) below n
             for command = (string-join (nthcdr i words) " ")
             when (let ((cancel (earwig--strip-cancel-word command)))
                    (earwig-find-commands (if cancel (car cancel) command)))
             return (cons (string-join (earwig--drop-wake-word-sound (seq-take words i)) " ")
                          command))))

(defun earwig--drop-wake-word-sound (words)
  "Return WORDS without the words they end with that sound like a wake word.
Up to three, like one of `earwig-wake-words' by `earwig--sound-key',
the fewest that are.  A wake word that starts with words of no
consonants, as \"hey\" in \"hey jarvis\", takes as many such words
before them too, as \"hay\" in \"hay Jarvis\"."
  (cl-loop for k from 1 to (min 3 (length words))
           for key = (earwig--sound-key (string-join (last words k) " "))
           for wake = (seq-find (lambda (wake)
                                  (let ((wake-key (earwig--sound-key wake)))
                                    ;; One consonant would match too many words
                                    (and (>= (length wake-key) 2) (equal wake-key key))))
                                earwig-wake-words)
           when wake
           return (let ((before (butlast words k)))
                    (dolist (_ (seq-take-while
                                (lambda (word) (string-empty-p (earwig--sound-key word)))
                                (split-string wake))
                               before)
                      (when (and before (string-empty-p (earwig--sound-key (car (last before)))))
                        (setq before (butlast before)))))
           finally return words))

(defun earwig--sound-key (text)
  "Return a rough key for how TEXT sounds: its consonants, simplified.
\"Zelda\", \"Selda\", \"sell the\" and \"cell to\" all give \"slt\"."
  (let ((key (downcase (replace-regexp-in-string "[^[:alpha:]]+" "" text))))
    (pcase-dolist (`(,from . ,to) '(("ph" . "f") ("th" . "t") ("c\\([eiy]\\)" . "s\\1")
                                    ("ck" . "k") ("[cq]" . "k") ("x" . "ks") ("z" . "s")
                                    ("d" . "t") ("b" . "p") ("g" . "k") ("v" . "f")
                                    ("[aeiouhwy]+" . "") ("\\(.\\)\\1+" . "\\1")))
      (setq key (replace-regexp-in-string from to key t)))
    key))

(defun earwig--stream-woken-transcribed (raw start kind)
  "Act on the transcription RAW of a segment at byte START after the wake word.
That's a segment Pincer's wake word started.  What's before the wake
word in it goes in as dictation, and what's after is the command, as
`earwig--stream-woken-split' tells them apart; all of it, if it can't.
KIND is as in `earwig--stream-commands'.  The wake word said again in
it starts the next command, see `earwig-repeated-wake-word'."
  (let* ((clean (if earwig-log (earwig--log-clean raw) (earwig-clean raw)))
         (split (or (earwig--stream-woken-split clean) (cons "" clean)))
         (commands (and (cdr split)
                        (earwig--split-at-wake-words (string-trim (cdr split))))))
    (when (earwig-heard-words-p (car split))
      (earwig--stream-insert (car split) start))
    (earwig--stream-follow-point)
    (earwig--stream-move-on start)
    (when earwig-log
      (earwig--log-woken-split raw clean split commands kind start))
    (if (null commands)
        ;; Not for "literal Zelda" alone, which Pincer took for the wake word
        (when (cdr split)
          (earwig--log-message "Wake word heard, but no command"))
      ;; Where the dictation was when it was said
      (earwig--with-command-place earwig--stream-target
        (cl-loop for (command . more) on commands
                 do (earwig--stream-woken-command
                     command
                     (cond ((not more) kind)
                           ((eq earwig-repeated-wake-word 'start-over) 'drop)
                           (t 'if-complete))))))))

(defun earwig--log-woken-split (raw clean split commands kind start)
  "Log how the transcription RAW of the segment at START was split.
CLEAN is RAW cleaned up, SPLIT its (BEFORE . COMMAND), COMMANDS the
commands said after a wake word each, KIND as in
`earwig--stream-commands'."
  (earwig--log "heard" "@%s after the wake word: %S" (earwig--log-seconds start) raw)
  (let* ((exact (earwig--split-at-wake-word clean))
         (at-command (and (not exact) (earwig--split-at-command clean)))
         (said-before (and at-command
                           (string-trim (string-remove-suffix (cdr at-command) clean)))))
    (earwig--log "split" "%s; dictation %S, commands %S%s"
                 (cond (exact "at the wake word")
                       (at-command
                        (if (equal said-before (string-trim (car at-command)))
                            "no wake word heard: at the commands it ends with"
                          (format "no wake word heard: at the commands it ends with, dropping %S, which sounds like it"
                                  (string-trim (string-remove-prefix (car at-command)
                                                                     said-before)))))
                       (t "neither a wake word nor commands heard: all of it is the command"))
                 (car split) commands
                 (if (eq kind 'command) "" (format " (%s)" kind)))))

(defun earwig--split-at-wake-words (text)
  "Return the parts of TEXT between the wake words in it, those with words.
See `earwig--split-at-wake-word'."
  (let (parts split)
    (while (setq split (earwig--split-at-wake-word text))
      (push (car split) parts)
      (setq text (cdr split)))
    (seq-filter #'earwig-heard-words-p (nreverse (cons (string-trim text) parts)))))

(defun earwig--stream-woken-command (command kind &optional buffer)
  "Run COMMAND, said after Pincer's wake word, as KIND says.
KIND is as in `earwig--stream-commands'.  If it isn't a command, say so.
In BUFFER, by default where the dictation goes."
  (setq buffer (or buffer (marker-buffer earwig--stream-target)))
  (cond
   ((eq kind 'drop)
    (earwig--log-message "Voice command dropped: %s"
                         (earwig--command-shown (earwig--command-text command))))
   ((earwig--strip-cancel-word command)
    (earwig--act-on-command command buffer))
   ((and (eq kind 'if-complete) (not (earwig--command-complete-p command)))
    (earwig--log-message "Voice command dropped, not complete: %s"
                         (earwig--command-shown (earwig--command-text command))))
   ((earwig-find-commands command)
    (earwig--act-on-command command buffer))
   (t
    (earwig--log-message "No voice command for %s"
                         (earwig--command-shown (earwig--no-command command buffer) t)))))

;;;; Inserting

(defun earwig--stream-fix-join (beg join end)
  "Apply corrections that span JOIN, between BEG and END.
Each segment had the corrections applied on its own; this catches the
WRONG split by a pause, allowing for the punctuation Orukeet puts at the
end of a segment, as in \"Aura. Keat\"."
  (let ((case-fold-search t)
        (join (copy-marker join))
        (end (copy-marker end)))
    (dolist (pair (earwig--corrections))
      (save-excursion
        (goto-char beg)
        (while (re-search-forward
                (earwig--correction-regexp (car pair) "[.,;:!?]*[ \t\n]+") end t)
          (when (< (match-beginning 0) join (match-end 0))
            (let ((wrong (match-string-no-properties 0)))
              (replace-match (earwig--match-case wrong (cdr pair)) t t)
              (earwig--log "cleanup" "correction %S => %S across two segments: %S"
                           (car pair) (cdr pair) wrong))))))))

(defun earwig--stream-follow-point ()
  "Have the segments spoken from now on go where point is.
See `earwig--follow-point'.  The segment being spoken ends where point
moved (`earwig--stream-cut-at-move').  The ones spoken already still go
where the dictation was, where their provisional text shows;
`earwig--stream-move-on' moves on after them.  Once recording has
stopped, everything has been spoken.  Not while a command is being
said, which runs where it was started (`earwig--command-place'): point
moved then counts once it's over, unless the command runs, and the
dictation goes on where that leaves point."
  (when (and (earwig-stream-recording-p) (not (earwig--stream-in-command-p)))
    (let* ((last (car (last earwig--stream-moves)))
           (place (copy-marker (if last (cdr last) earwig--stream-target) t)))
      (if (not (earwig--follow-point place))
          (set-marker place nil)
        (let ((start (earwig--stream-cut-at-move)))
          (earwig--log "segment" "point moved: what's said from @%s goes to %s at %d"
                       (earwig--log-seconds start) (marker-buffer place) (marker-position place))
          (if (and last (= (car last) start))
              ;; Moving again before anything was said there
              (progn
                (set-marker (cdr last) nil)
                (setcdr last place))
            (setq earwig--stream-moves
                  (append earwig--stream-moves (list (cons start place))))))))))

(defun earwig--stream-cut-at-move ()
  "End the segment being spoken as point moves; return where the next starts.
If it has speech, it's cut at the quietest moment of the last 0.3 s
measured, and queued; what's after that starts the next one.  Without
any audio measured to cut, the segment being spoken is left whole, to
go where point was.  Never a command, see `earwig--stream-follow-point'."
  (let ((frames (min 10 (/ (max 0 (- earwig--stream-read earwig--stream-segment-start))
                           earwig--stream-frame-bytes))))
    (cond
     ((not earwig--stream-speech)
      earwig--stream-segment-start)
     ((< frames 1)
      (1+ earwig--stream-segment-start))
     (t
      (let ((cut (earwig--stream-quietest earwig--stream-read frames)))
        (earwig--stream-cut cut nil "as point moved")
        (earwig--stream-restart-segment cut)
        cut)))))

(defun earwig--stream-point-moved ()
  "Have the dictation follow point as soon as a command has moved it.
For `post-command-hook' while streaming: the segment being spoken ends
where point moved, rather than when the audio is next measured, up to
0.2 s later.  See `earwig--stream-follow-point'."
  (when (and (earwig-stream-recording-p) earwig--stream-target)
    ;; An error here would take the function off the hook
    (condition-case err
        (let ((place (copy-marker (or (cdar (last earwig--stream-moves))
                                      earwig--stream-target))))
          (when (earwig--follow-point place)
            (earwig--stream-measure))
          (set-marker place nil))
      (error (message "Following point failed: %s" (error-message-string err))))))

(defun earwig--stream-after-command ()
  "Have the rest of the dictation go where a command left point.
That's a command given while dictating; what's said after it goes there
even if it was being said while the command ran.  The dictation starts
anew there, after anything the command inserted, such as the closing
markup of \"format bold\", so \"scratch that\" leaves that alone."
  (when earwig--stream-dir
    (earwig--stream-drop-moves)
    (earwig--follow-point earwig--stream-target)
    (earwig--stream-break)))

(defun earwig--stream-drop-moves ()
  "Forget where point moved to, see `earwig--stream-moves'."
  (pcase-dolist (`(,_ . ,place) earwig--stream-moves)
    (set-marker place nil))
  (setq earwig--stream-moves nil))

(defun earwig--stream-move-on (start)
  "Have the segment at byte START go where point was when it was spoken.
Dictation moving on ends the dictation so far."
  (let (place)
    (while (and earwig--stream-moves (<= (caar earwig--stream-moves) start))
      (when place
        (set-marker place nil))
      (setq place (cdr (pop earwig--stream-moves))))
    (when place
      (set-marker earwig--stream-target place (marker-buffer place))
      (set-marker place nil)
      (earwig--stream-break))))

(defun earwig--stream-break ()
  "End the streaming dictation so far, if one is going on.
It becomes one undo step, and the next segment starts anew at
`earwig--stream-target', not joined to the one before."
  (when earwig--stream-dir
    (earwig--stream-accept-group)
    (setq earwig--stream-join nil)))

(defun earwig--stream-accept-group ()
  "Make the dictation so far one undo step."
  (when earwig--stream-change-group
    ;; The buffer may have been killed while the segments came in
    (ignore-errors
      (accept-change-group earwig--stream-change-group)
      (undo-amalgamate-change-group earwig--stream-change-group)
      ;; Kept from what's dictated next, which may come before a command does that
      (pcase-dolist (`(,buffer . ,_) earwig--stream-change-group)
        (with-current-buffer buffer
          (undo-boundary))))
    (setq earwig--stream-change-group nil)))

(defun earwig--stream-insert (raw start)
  "Clean up the transcribed segment RAW, at byte START, and insert it.
It goes where point was when it was spoken: after the previous segment,
unless point had moved.  Point follows the text."
  (earwig--stream-follow-point)
  (earwig--stream-move-on start)
  (let* ((target earwig--stream-target)
         (buffer (marker-buffer target))
         ;; A command after a wake word in it, with sox, runs there
         (text (and buffer (earwig--with-command-place target
                             (earwig--process-text raw buffer (marker-position target))))))
    (when text
      (unless earwig--stream-change-group
        (setq earwig--stream-change-group (prepare-change-group buffer))
        (activate-change-group earwig--stream-change-group))
      (with-current-buffer buffer
        (let* ((pos (marker-position target))
               (back (earwig--evil-stepped-back-p (point) pos))
               (follow (or back (= (point) pos)))
               (windows (cl-remove-if-not (lambda (window) (= (window-point window) pos))
                                          (get-buffer-window-list buffer nil t))))
          (cond
           ((earwig--terminal-p buffer)
            (earwig--send-to-terminal text))
           ;; Headings and items, which may move on to another place
           ;; Each segment is a dictation of its own for "scratch that":
           ;; what was said since the last pause
           ((consp text)
            (pcase-let ((`(,start . ,end) (save-excursion (earwig-insert-parts text pos))))
              (set-marker target end)
              (setq earwig--stream-join nil
                    earwig--last-dictation
                    (list (copy-marker start t) (copy-marker target)
                          (buffer-substring-no-properties start target)))))
           (t
            (let ((start (copy-marker pos)))
              (save-excursion
                (goto-char pos)
                (insert text))
              (when earwig--stream-join
                (earwig--stream-fix-join earwig--stream-join start target))
              (setq earwig--stream-join (copy-marker start)
                    earwig--last-dictation
                    (list (copy-marker start t) (copy-marker target)
                          (buffer-substring-no-properties start target)))
              (set-marker start nil))))
          (when follow
            (goto-char (if back (1- target) target)))
          (dolist (window windows)
            (set-window-point window target))))
      ;; Provisional text of a later segment, shown before this text went
      ;; in before it, was fitted to what was there then
      (pcase-let ((`(,later-raw . ,later-end) earwig--stream-provisional-raw)
                  (later earwig--stream-provisional-for))
        (when (and later later-raw (/= later start)
                   (not (earwig--terminal-p buffer)))
          (earwig--stream-show-provisional later-raw later later-end))))
    ;; Said after a wake word in it, Pincer's missed
    (earwig--run-commands-after-dictation target)))

(defun earwig--stream-finish ()
  "Wrap up the streaming dictation: one undo step, indicator off."
  (earwig--show-phase nil)
  (setq earwig--command-heard nil)
  (earwig--stream-accept-group)
  (when (overlayp earwig--stream-overlay)
    (delete-overlay earwig--stream-overlay))
  (when earwig--stream-provisional-for
    (earwig--stream-provisional-done earwig--stream-provisional-for))
  (when earwig--stream-dir
    (delete-directory earwig--stream-dir t))
  (earwig--stream-drop-moves)
  (remove-hook 'pre-command-hook #'earwig--stream-flush-on-key)
  (remove-hook 'post-command-hook #'earwig--stream-point-moved)
  (setq earwig--stream-dir nil
        earwig--stream-sent-from nil
        earwig--stream-flushed nil
        earwig--stream-heard nil
        earwig--stream-commands nil
        earwig--stream-overlay nil
        earwig--stream-join nil))

(provide 'earwig-stream)
;;; earwig-stream.el ends here
