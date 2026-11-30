# Speech detection with a VAD in Pincer (built; not tried with the live microphone)

Both sides are built. Pincer runs a voice activity detector (VAD), Silero VAD, on the audio it
already reads, on by default (`--no-vad` turns it off), and tells Earwig where speech starts and
ends (see "Pincer's side, as built"). While Pincer records, Earwig uses that to tell speech from
other sound, in place of the loudness test it runs in Emacs otherwise (see "Earwig's side, as
built"). The aim is dictation and commands that end on time with music, TV or a fan in the
background, fewer transcriptions of noise, and less audio work in Emacs. It hasn't been tried
with the live microphone and real background sound yet: see "Still open".

It builds on Pincer ([wake-word.md](wake-word.md)). Pincer stays optional (see "Pincer stays
optional").

## Background

### How speech is told from noise without the VAD

This is how it was before, and still is with sox or `--no-vad`. It is all in Emacs Lisp, and it is a loudness test, not a speech model. Neither the speech server
nor Pincer decides what is speech:

| Part | What it analyses | For |
|------|------------------|-----|
| sox or Pincer | nothing: they write raw 16 kHz, 16-bit mono samples to a file | — |
| Emacs (`earwig-stream.el`, `earwig.el`) | the new bytes of that file, every 0.2 s | speech vs. noise, pauses, segment cuts, the end of a command, the silence timeout |
| Pincer's openWakeWord model | 80 ms blocks | the wake word only |
| Orukeet | only the segments Earwig sends | transcription |

Streaming dictation (`earwig--stream-measure`):

1. A timer reads the bytes added since the last time, every 0.2 s.
2. `earwig--frame-level`: the RMS of each 30 ms frame (480 samples).
3. `earwig--stream-noise`: the last ~10 s of levels (330 frames) are kept. The noise is the
   quietest tenth of them, and no less than `earwig-stream-noise-floor` (10). There is no
   estimate until 10 frames (0.3 s), so nothing counts as speech before that.
4. `earwig--stream-frame`: a frame is loud above `earwig-stream-speech-ratio` (3.0) times the
   noise. It's speech once loud frames last `earwig-stream-speech-onset` (0.15 s, 5 frames), which
   leaves out clicks, knocks and keys. `earwig--stream-speech-end` is where the last speech ends.
5. On that:
   - A segment is cut in the middle of a pause of `earwig-dictation-pause` (1.5 s).
   - A segment without a pause is cut at `earwig-stream-max-segment` (15 s), at the quietest
     frame of the last 1.5 s (`earwig--stream-quietest`).
   - A segment with no speech is dropped, as Orukeet invents text from noise. When the
     recording stops and no segment was cut at all, the rest is sent anyway.
   - A command ends at `earwig-command-pause` or `earwig-unfinished-command-pause`.
   - With Pincer's wake word, the dictation is cut at a quiet stretch of at least 0.2 s
     (`earwig--stream-wake-gap`) ending 0.4 s (`earwig--stream-wake-length`) before the
     detection (`earwig--stream-wake-cut`, `earwig--stream-loud-between`).
   - The silence timeout counts from the last speech (`earwig-dictation-silence-timeout`,
     `earwig--stream-stop-if-silent`).

Command recordings (a command key, or after the wake word) use a copy of this:
`earwig--auto-stop-tick` reads the growing WAV every 0.2 s, with a noise history of its own, reset
for each recording. It has **no onset requirement**: a single loud 30 ms frame counts as speech.

`earwig-check-setup` uses frame levels only to warn about a microphone that records near-silence
(`earwig--check-level`).

What follows from it:

- Sustained sound that isn't speech counts as speech: music, TV, others talking, a vacuum cleaner.
  It keeps segments from ending, and the silence timeout from stopping dictation.
- The noise follows a steady change within seconds, and continuous talk doesn't raise it.
- The cost is a Lisp loop over 16,000 samples per second of audio.

### The case that prompted it: "pause" over music

The user has a command of their own, "pause", that pauses Spotify. Earwig hears "pause", but the
recording stays open and the command keeps listening, as though something were still being said.
Read from the code, not reproduced: whether this was a command key or the wake word wasn't
established; both go through `earwig--auto-stop-tick`. Three things combine:

1. **Music counts as speech.** The noise settles on the quiet parts of the music, the loud parts
   are over 3× that, and a command recording takes a single loud frame as speech. The 1.5 s of
   quiet that ends the command doesn't come.
2. **The preview hears the music too.** The command stops once a preview covers all the speech
   and reads as complete (`earwig--command-heard-complete-p`, `earwig--preview-tick`). With
   vocals, Orukeet transcribes lyrics after "pause", and that isn't a command. It waits for
   `earwig-unfinished-command-pause` then, which needs quiet too, so it runs until the key, C-g,
   or `earwig-recording-timeout` (300 s).
3. **The music can't stop itself.** Spotify plays until "pause" runs, and "pause" runs only once
   the music is quiet.

## The idea

### Pincer stays optional

Agreed: Earwig must run with sox alone, without Pincer. A VAD needs a model runtime, which Emacs
doesn't have. The sox path has nothing to run one in except another helper beside sox, which
would be Pincer again. The speech server isn't a place for it either: Earwig only uses its
transcription endpoint. So the VAD only helps while Pincer records. With sox recording, the
loudness test above stays, as it is.

Commands after the wake word are always recorded through Pincer, even with `earwig-recorder` set
to `sox`. So in hands-free mode those commands would get the VAD even when sox records the rest.

### Dependencies

Found (CPU since measured, see "Pincer's side, as built"):

- No new package. openWakeWord (`openwakeword>=0.6,<0.7` in Pincer's `pyproject.toml`) comes
  with Silero VAD: `openwakeword.VAD` in `openwakeword/vad.py`, and the model,
  `openwakeword/resources/models/silero_vad.onnx` (1.8 MB), is in Pincer's `.venv` already,
  downloaded with the feature models. It runs on onnxruntime, which Pincer needs already
  (held below 1.24 on Intel Macs).
- It's the older Silero v4: LSTM state (`h`, `c`), 30 ms frames by default
  (`predict(x, frame_size=480)`). Pincer reads 80 ms blocks (`BLOCK_SAMPLES = 1280` in
  `src/earwig_pincer/listener.py`), not a multiple of 480. But openWakeWord itself runs it on
  640-sample (40 ms) frames (`VAD.__call__`), two to a block, and Pincer does the same: no
  buffering to frame boundaries is needed.
- openWakeWord can already accept a wake word only when the VAD hears speech
  (`vad_threshold` of its `Model`, in `openwakeword/model.py`).
- Silero v5 is newer. Taking it means shipping its file ourselves (MIT license), still on
  onnxruntime alone; whether onnxruntime < 1.24 runs it wasn't checked.
- CPU: measured on the i7-8700B, about 0.4 ms a 40 ms frame, 1% of one core.

### What Earwig would get (suggested)

Pincer reports where speech starts and ends, as positions on its stream, which map exactly onto
the recording (as `wake` positions do: a position less the recording's `from`). Earwig would use
them in place of the levels while Pincer records. The protocol is decided and built (see
"Pincer's side, as built"). With it:

**Dictation**

1. Segments end on time with background music, TV or a fan. Today sustained non-speech keeps a
   segment open until the forced cut at `earwig-stream-max-segment`.
2. Fewer invented transcriptions: segments and provisional passes without speech wouldn't reach
   Orukeet, which makes up text from noise.
3. Better cut points: at the real start and end of speech, rather than the quietest frame
   (`earwig--stream-quietest`), so fewer words split between two segments.
4. The silence timeout works with background audio. With the loudness test, music counts as
   speech and dictation never stops by itself.
5. Soft or distant speech is caught in a noisy room. The 3× ratio misses it; a VAD depends far
   less on level.
6. The tuning options mostly stop mattering with Pincer: `earwig-stream-speech-ratio`,
   `earwig-stream-speech-onset`, `earwig-stream-noise-floor`.
7. Shorter segments for the server: silence before and after the speech trimmed off, so
   transcription is quicker.

**Commands**

8. The end of a command is found over instrumental music: the "pause" case above. With vocals,
   only partly (see "Things to get right").
9. Commands given with a key ignore clicks and knocks, which they don't today, as they have no
   onset requirement.
10. Commands could end sooner: with a confident end of speech, `earwig-command-pause` might drop
    from 1.5 s to perhaps 0.7–1 s. A guess, not measured.
11. Fewer previews: none while there has been no speech since the last one
    (`earwig--preview-tick`, `earwig--stream-maybe-provisional`).

**Wake word**

12. Fewer false triggers: openWakeWord's `vad_threshold` accepts a wake word only over speech. It
    filters music and noise, not speech on TV.
13. A more exact cut before the wake word: at the start of the speech the wake word is in, rather
    than looking for 0.2 s of quiet before it (`earwig--stream-wake-cut`).
14. "Nothing said before the wake word" (`earwig--stream-loud-between`) told more reliably, so
    less dictation is lost to the command or taken for it.

**Emacs and diagnostics**

15. Less work in Emacs: no reading the audio and taking its RMS in Lisp every 0.2 s while Pincer
    records.
16. Diagnostics: VAD scores in `earwig-log`, and a setup check that asks you to say something and
    tells speech was heard, not just sound.

## Pincer's side, as built

In Pincer's README, "Protocol" and "Speech", and its options; summed up here for Earwig's side.

**The model.** Silero v4, as openWakeWord ships it (`openwakeword.VAD_MODELS`), downloaded with
the feature models by `--download-models`; nothing new to install. Pincer runs the ONNX model
itself (`src/earwig_pincer/vad.py`) on 40 ms frames, rather than through openWakeWord's `VAD`
class or `Model(vad_threshold=...)`, which would run a second copy on the same audio. It never
resets during a run.

**Speech and pauses** (`src/earwig_pincer/speech.py`). Two thresholds and two times:

| Option | Default | |
|--------|---------|-|
| `--vad-threshold` | 0.5 | A frame at this or more can start speech |
| `--vad-end-threshold` | 0.15 less (0.35) | Below this, speech can end; between the two keeps speech going but doesn't start it |
| `--vad-onset` | 0.12 s | Speech counts once it has lasted this (3 frames): leaves out clicks and knocks |
| `--vad-hangover` | 0.3 s | Speech ends once this has passed without it (8 frames); a shorter pause is within it |

The hangover is deliberately short: Pincer reports fine-grained spans and Earwig keeps deciding
what a pause is (`earwig-dictation-pause`, `earwig-command-pause`, the silence timeout), counted
from where the speech ended, not from when the event came. So the hangover delays the event but
not the pause, and has to stay shorter than the shortest pause Earwig uses.

**Events** (positions are bytes on the stream, as `wake`'s):

| Event or field | |
|----------------|-|
| `ready`'s `vad` | `{"model": "silero-v4", "threshold", "end_threshold", "onset", "hangover", "frame"}` (bytes), or `null` with `--no-vad`. Missing from an older Pincer. Earwig uses the VAD only when it's an object, else the loudness test |
| `speech-start` | `from`, `position`, `score`: speech started at `from`, reported an onset later at `position`; `score` the mean over the onset |
| `speech-end` | `from`, `to`, `position`, `peak`, `mean`: the speech from `from` to `to`, reported a hangover later; `peak` and `mean` its scores, the confidence (a low `mean` could keep a segment from Orukeet) |
| `wake`'s `speech`, `vad` | `speech`: where the speech the wake word is in started (the speech going on, or one that ended up to 0.5 s before it), or `null`; `vad`: the highest score in the second before. For the cut before the wake word (`earwig--stream-wake-cut`) and "nothing said before it" (`earwig--stream-loud-between`): if `speech` is well before the wake word, something was said before it without a pause |
| `started`'s `speech` | `[[from, to], …]`: the speech since the recording's `from`, `to` `null` for speech going on. A recording started in the past knows what speech it holds already, though those events went out before it was asked for |
| `peak`'s `vad` | With `--debug`, as `wake`'s, for choosing `--wake-vad` |
| `vad` | With `--debug` only: `position`, `scores`, the scores of each frame up to `position`, 25 a second, for tuning and `earwig-log` |

Speech going on as Pincer stops (`end`, `quit`) is ended first. `earwig-pincer--event` has no
catch-all in its `pcase`, so an Earwig older than its side of this ignores all of it; it logs the
lines.

**Wake words.** `--wake-vad SCORE` reports a wake word only if the VAD scored SCORE or more in the
second before it. Off by default, until `wake`'s `vad` has been seen with the live microphone.

Seen on macOS `say` speech (`tests/test_cli.py`): a sentence, 0.6 s quiet, then "Hey Jarvis,
delete that line": two spans, the sentence's ending on time, the command's holding the wake word,
with `wake`'s `speech` at its start; the 0.28 s comma pause stayed within the speech.

Seen on white noise, not on real background sound: Silero v4 is unreliable on it. At one level
(σ ≈ 1000) it scored 0.6–0.8 throughout, as speech; quieter and louder noise stayed low after a
brief rise when it began. Music, TV and a fan with the live microphone are still to try, before
relying on it for item 1 or the "pause" case.

## Earwig's side, as built

**Where the speech is kept** (`earwig-pincer.el`). `ready`'s `vad`, when it's an object, is kept
in `earwig-pincer--vad`; a recording started then gets the process property `earwig-vad` on the
pipe process standing for it. Its `earwig-speech` property holds the speech in it as
`(FROM TO MEAN)`, newest first, in bytes of the recording (positions less `started`'s `from`):
from `started`'s `speech` (no mean known), then each `speech-start` (TO and MEAN nil) and
`speech-end` (matched by FROM). Events before `started` are left out, as `started` covers them.
`wake`'s `speech` goes to `earwig-stream-wake` as a second argument. The stream and command code
only look at the process properties (`earwig--vad-p`, `earwig--vad-spans` in
`earwig-stream.el`), so they don't depend on `earwig-pincer.el`.

**Told anew each time, not frame by frame.** Where speech ends is known only a hangover after,
so rather than update state frame by frame, Earwig derives it from the spans for each 30 ms frame
end it measures (`earwig--stream-vad-frame`): the segment has speech if a span overlaps it; the
last speech ends at the latest span end before the frame, or at the frame for speech going on;
the quiet is from there, or from the segment's start. A `speech-end` arriving later corrects the
quiet by itself. The decisions after it (pause, command end, longest segment, silence timeout)
are the same code for both paths. No audio is read to measure it; the levels list stays empty.

| Where | Loudness test | With the VAD |
|-------|---------------|--------------|
| `earwig--stream-measure` | RMS of each frame against the noise | `earwig--stream-vad-frame` from the spans; the audio isn't read |
| `earwig--auto-stop-tick` (commands) | RMS of each frame, no onset | the same three values from the spans, at the recording's size (`earwig--recorded-size`) |
| `earwig--stream-quietest` (longest segment, point moved) | the quietest frame of the levels kept | the middle of the longest gap between spans in the window (`earwig--vad-gap`); with none, the window's levels measured now (`earwig--stream-levels-to`) |
| `earwig--stream-wake-cut` | a 0.2 s quiet stretch ending 0.4 s before the wake word | the middle of the gap before the speech the wake word is in (`wake`'s `speech`, or found in the spans); the segment's start if that speech began before it (`earwig--stream-vad-wake-cut`) |
| `earwig--stream-loud-between` | loud frames for the onset | any span overlapping |
| `earwig--stream-restart-segment` | levels replayed | derived again |
| Segment and provisional audio sent | whole | trimmed to the speech, `earwig-vad-margin` (0.3 s) each side (`earwig--stream-trim`); the log says `sent [from–to]` |

**Low-confidence speech.** Spans whose `mean` is below `earwig-vad-min-score` (0.5) are left out
of everything above, once they've ended; until then they count. Spans from `started` have no mean
and always count.

**Previews.** While the pause after a command is listened for (`earwig--auto-stop-timer`, not
pushed to talk), `earwig--preview-tick` transcribes only if speech ended after the last preview
(item 11), on both paths.

**Not done.** Earwig doesn't pass `--wake-vad`; the setup check doesn't use the VAD (item 16);
command recordings, which Pincer writes as WAV and Earwig sends whole, aren't trimmed. Delays: a
pause is counted up to the audio measured, while Pincer reports the start of speech an onset and
up to one 80 ms block after it, so a pause may be taken as long enough up to ~0.2 s early if
speech had just begun again, as the loudness test's own onset allows in dictation. With the VAD,
a pause before the wake word shorter than the hangover (0.3 s) isn't seen, so the cut falls back
to splitting by the text, where the loudness test would cut at a pause of 0.2 s.

**Tests.** Unit tests feed spans through the process properties (`earwig-test-vad-spans`,
`-pincer-vad-events`, `-stream-vad`, `-stream-vad-wake-cut`, `-command-pause-vad`,
`-preview-after-speech`). The tests that run Pincer on `say` speech
(`earwig-test-pincer-recorder-*`, `-listen-*`) now go through the VAD, as Pincer has it on by
default.

## Options considered

- **Silero VAD in Pincer** (this document): the most to gain, for the dictation and commands Pincer
  records. Suggested, not agreed.
- **Ending a command on its transcription** (suggested as the first thing to try, for every
  recorder, sox included): once the preview reads as a complete command and later previews add no
  new words for `earwig-command-pause`, run it. Music without vocals transcribes as nothing, so
  "pause" would run; lyrics Orukeet transcribes still get in the way. A small change in Emacs.
  Not agreed; it could be a roadmap or backlog item of its own.
- **Running a complete command at the start of what's heard:** when the preview starts with a
  complete command followed by what isn't one, run it at a pause in the speech. Needs care with
  commands that take more words ("go to line" and its number). Suggested only.
- **The onset requirement for command recordings,** as dictation has (0.15 s): cheap, helps with
  clicks, not with music. Suggested only.
- **A VAD beside sox,** in another helper: rejected, as that helper would be Pincer again.
- **The speech server's VAD:** Orukeet's runtime has Silero VAD support (`--vad-model`), but no
  VAD model is installed (wake-word.md, "Options considered"), and Earwig only uses the
  transcription endpoint, so it can't ask the server where speech is. Not pursued.

## Things to get right when building it

- **Two paths.** Pincer's VAD and the loudness test in Emacs must behave alike where they can, and
  be documented and tested both ways. The sox path stays as it is.
- **Singing and speech on TV are speech** to a VAD. Commands over music with vocals stay hard,
  and lyrics in the preview stay a problem whatever the VAD says (case 2 above).
- **Latency.** Silero gives a score per 40 ms frame, and a stable speech/no-speech decision needs
  some smoothing, a hangover (0.3 s), which delays the `speech-end` event. It must not make pauses
  later than today's 1.5 s: Earwig counts a pause from the event's `to`, not from when it came.
- **Framing.** Done: 640-sample frames, two to a block; positions are bytes on the same stream as
  `wake`.
- **The silence timeout** (`earwig-dictation-silence-timeout`) should count from the VAD's last
  speech when Pincer records, so it works with background audio.
- **The wake-word case outside dictation** records through Pincer with `earwig-recorder` `sox` as
  well, so the command-recording path (`earwig--auto-stop-tick`) needs the VAD even then.
- **Pincer's events** are handled in `earwig-pincer--event`; new ones must be ignored by an Earwig
  that doesn't know them (they are), and an older Pincer must still work with a newer Earwig: no
  `vad` in `ready` means the loudness test.

## Decided

1. Built in Pincer, on by default, `--no-vad` to turn it off. Ending commands on their
   transcription is still open as an item of its own (see "Options considered").
2. Silero v4, as openWakeWord ships it. v5 would need its own file, a different input (`state`,
   512-sample frames with 64 of context) and a check on onnxruntime < 1.24; not taken.
3. The protocol: `speech-start` and `speech-end` events with positions and scores, the speech in
   `started` and `wake`, and per-frame scores only with `--debug` (see "Pincer's side, as built").
4. Wake words filtered with the VAD only with `--wake-vad`, off by default; done in Pincer from its
   own scores, not openWakeWord's `vad_threshold`.
- Pincer's defaults: thresholds 0.5 and 0.35, onset 0.12 s, hangover 0.3 s; CPU about 1% of one
  core on the i7-8700B.
- No fallback inside Pincer: a missing VAD model is a setup error at startup, as a missing feature
  model is (they're downloaded together). With `--no-vad`, Earwig sees `"vad": null`.

Decided when building Earwig's side:

5. The VAD alone while Pincer records with it: no loudness test beside it, and no Earwig option
   to ignore it; `--no-vad` in `earwig-pincer-command` gives the loudness test back.
6. A cut inside continuous speech (longest segment, point moved) goes in a VAD gap if the window
   has one, else at the quietest frame of the window's levels, measured just then.
7. The pauses stay as they are, the same settings for both paths, until measured live.
8. Speech with a mean below `earwig-vad-min-score` (0.5, a guess) counts as noise.
9. Segments and provisional passes are sent trimmed to the speech, `earwig-vad-margin` (0.3 s)
   each side.
10. A command is previewed only after new speech, on both paths.
11. The loudness options stay, documented as sox's; the manual has a section on the two paths
    ("Telling speech from noise").

## Still open

- Pincer's defaults, `earwig-vad-min-score` and `earwig-vad-margin` with the live microphone and
  background sound (see the white noise above); steps in `docs/testing/hands-free.md`, section 13.
- Whether `earwig-command-pause` and `earwig-dictation-pause` get shorter with the VAD.
- Whether Earwig passes `--wake-vad`, and what SCORE, once `wake`'s `vad` has been seen live.
- A setup check that asks you to say something and tells speech was heard (item 16).
- Trimming command recordings too.
