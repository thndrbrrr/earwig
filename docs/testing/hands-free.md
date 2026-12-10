# Testing hands-free dictation and commands

Steps to check, by hand, that dictation and voice commands started by the wake word work and are reliable. Run them after changing Earwig or Pincer, or a setting below.

The steps assume this setup (deimos):

- Pincer records (`earwig-recorder` is `pincer`), and listen mode is on.
- The wake word is "Zelda" (`earwig-wake-words`).
- The pause settings are:
  - `earwig-dictation-pause`: 1.75 s
  - `earwig-command-pause`: 1.25 s
  - `earwig-unfinished-command-pause`: 3 s, the default

With other values, adjust the times below. Use a scratch Org buffer with a few lines of text in it.

## Before you start

1. Restart Emacs, so the current Earwig is loaded.
2. Turn the log on and show it in a window beside the scratch buffer:
   ```elisp
   (setopt earwig-log t)
   ```
   Then `M-x earwig-show-log`. For each step, you can see in *earwig-log* what Pincer heard, what Orukeet wrote, and what Earwig did with it.

## 1. Messages and settings

3. Turn listen mode off and on again.
   - Off: it says `Earwig listen mode off; Pincer still records (earwig-recorder)`.
   - On: it says `Earwig listen mode on: listening for "zelda"`.
4. `C-h v earwig-dictation-pause` shows 1.75, and `C-h v earwig-command-pause` shows 1.25.

## 2. Commands outside dictation

5. Say "Zelda, go to top". It runs about 1.25 s after you stop.
   - The log shows a `pincer<` line with `"event": "wake"`, then `record`, `orukeet` and `command` lines.
6. Say it a few times, a little carelessly. Orukeet may write the wake word as "Zella" or "sell the"; the command should still run. The `orukeet` line shows how Orukeet wrote it.
7. Tap Cmd-f and say "go to bottom". It stops by itself after 1.25 s and runs.
8. Say "Zelda, go to line three".
   - If Orukeet writes "guru line three", the `cleanup` lines show whether your command correction for it applied, and whether the command needed it.
   - Without a correction for it, add `"guru line" => "go to line"` to `my/voice-corrections-commands`.

## 3. A command while dictating, without a pause

9. Start dictating, and say in one breath: "This is a quick test zelda delete last word".
   - While you speak, the grey dictation stays in the buffer. A blue ▶ shows in the echo area once Pincer hears "Zelda".
   - "This is a quick test." goes in, then "test" is deleted.
   - No "Zelda", "sell the" or the like is left in the text.
   - In the log:
     - a `pincer<` wake line;
     - a `wake` line saying whether Earwig cut at a pause or took the whole segment as the command;
     - a `split` line showing how the dictation and the command were told apart.
10. Repeat it with a breath, about half a second, before "Zelda". The dictation goes in as soon as you say "Zelda", not after the command. The `wake` line says "cut at the pause". Pincer's VAD only tells a pause longer than its hangover (0.3 s): after a shorter breath the whole segment is the command, and the dictation goes in with it, split by its text.
11. Repeat it several times, faster and slower. Each time, note from the `orukeet` and `split` lines how Orukeet wrote "Zelda":
    - correctly ("at the wake word");
    - as a sound-alike ("dropping "sell the", which sounds like it");
    - or as something unlike it.

    If the whole sentence goes in as text, see whether there's a `pincer<` wake line at that moment. If there isn't, Pincer didn't hear "Zelda".

## 4. When a command ends

12. Say "Zelda go to top" and stop. It runs about 1.25 s later. The `segment` line says "as a complete command, after …s of quiet".
13. Say "Zelda go to line", wait about 2 s, then say "twelve". Point goes to line 12.
14. Say "Zelda go to line" and stay silent. After about 3 s it says `No voice command for "go to line"`.

## 5. What isn't a command

15. Say "Zelda banana". There's a message, and nothing is dictated.
    - Say "Zelda" and a sentence of more than 8 words. The message shows its first 8 words, then `…" [N more words not shown]`.
16. Say "Zelda delete last word, never mind". It says "Voice command cancelled", and nothing is deleted.
17. While dictating, say in one breath "This is a test zelda banana".
    - "This is a test." goes in, then `No voice command for "banana"`.
    - If Orukeet didn't write "Zelda", it can't tell the dictation from the command, so "This is a test" is lost too. The `split` line then says "neither a wake word nor commands heard".

## 6. Saying the wake word again

Leave about a second between the two "Zelda"s: Pincer ignores a second detection within 1 s.

18. Say "Zelda select last sentence zelda format bold" in one breath. Both run, and the sentence ends up bold.
19. Say "Zelda go to line zelda go to top". The first is dropped, with `Voice command dropped, not complete`, and the second runs.
20. Repeat 18 and 19 while dictating, and then with a breath before the second "Zelda". Same results.
21. `(setopt earwig-repeated-wake-word 'start-over)` and repeat 18. Only "format bold" runs. Set it back afterwards with `(setopt earwig-repeated-wake-word 'next-command)`.

## 7. Undo and "scratch that"

22. Dictate a sentence, then say "Zelda scratch that". Only that sentence goes.
23. Dictate, give a command, and dictate again. Then say "Zelda undo" several times. Each one goes further back, through each stretch of dictation and each command, and never redoes.
24. Then say "Zelda redo". It redoes the last undo.
25. Repeat 23 with `C-/` instead of the voice command. Each press undoes one stretch.

## 8. Interruptions

26. Click somewhere else in the buffer while saying a command, as "Zelda select last sentence". The command still runs whole, where you started it, and dictation goes on where it leaves point. The same outside dictation, and with a click into another window. The log's `command` line says "back to …, where it was started".
27. Tap the dictation key in the middle of a command to stop recording. The command still runs.
28. Hold the space bar to dictate and say "… zelda go to top". It works the same as without the key.

## 9. Provisional text

29. Dictate, take a breath, then say "Zelda go to top". The dictation goes in at once, as its grey text showed. The `segment` line says "kept as heard".
30. `(setopt earwig-wake-word-keeps-provisional-text nil)` and repeat. Same text, a moment later: it's transcribed again, with an extra `orukeet` line. Set it back with `t` afterwards.

## 10. Without Pincer

31. `(setopt earwig-recorder 'sox)`. Dictate, pause, say "Zelda, go to top", and pause. It runs after 1.25 s.
32. Say "Zelda go to line" and pause. It goes in as text, "Zelda" and all, after 1.75 s.
33. `(setopt earwig-wake-word-commands-end-at-pause nil)`. Commands now wait 1.75 s and are transcribed once more before they run.
34. Set both back:
    ```elisp
    (setopt earwig-recorder 'pincer
            earwig-wake-word-commands-end-at-pause t)
    ```

## 11. False detections

35. Talk normally, or play a video, with listen mode on, for a few minutes. Any `pincer<` wake line in the log that you didn't say is a false detection. Note its score: your threshold is 0.2, which is low.

## 12. The log

36. In *earwig-log*, check that every line has a time and a category.
37. For a dictated sentence, the lines come in this order:
    - an `orukeet` line with Orukeet's words as it wrote them;
    - a `cleanup` line for each step that changed them (filler words, corrections, spoken punctuation, fitting the text in);
    - a `heard` line with what was inserted.
38. Dictate "um, this is fine comma really". The `cleanup` lines show the filler word dropped and "comma" turned into ",".
39. `(setopt earwig-log nil)` and dictate. Nothing more is added to the log.

## 13. Speech over background sound (Pincer's VAD)

The `ready` line in the log has `"vad": {"model": "silero-v4", …}`, and dictation's first `record` line says "speech told by its VAD". `segment` lines say "speech told by Pincer's VAD", and "sent [from–to]" when silence was left out.

40. Play music without vocals, at a moderate level, from speakers. Dictate two sentences with a pause between them. Each goes in at its pause, not 15 s later at the longest segment.
41. With the music still playing, say "Zelda pause" (or another command), and stop. It runs about 1.25 s later; the `record` line says "a complete command after …s of quiet, as Pincer's VAD told it".
42. The same with a song with vocals. The VAD hears the singing as speech, so this may still fail: note what happens.
43. The same with a fan or a running tap near the microphone, and with a TV talking in the background.
44. Start dictating, say a sentence, then stay silent with the music playing. Dictation stops after `earwig-dictation-silence-timeout` (shorten it to 20 s for this with `(setopt earwig-dictation-silence-timeout 20)`, and set it back afterwards).
45. Speak softly, from across the room. Note whether segments are lost. In the log, `speech-end` lines carry a `mean`: speech with a mean below `earwig-vad-min-score` (0.5) counts as noise.
46. For each `segment` line with "sent", check that the first and last words were transcribed whole.
47. Add `"--no-vad"` to `earwig-pincer-command`, restart Pincer (`M-x earwig-pincer-stop`, then `M-x earwig-pincer-start`), and repeat 40 and 41. They now behave as with sox: the music keeps the segment and the command open. Take `"--no-vad"` out again afterwards.

## What to note

- Any time "Zelda", or something like it, ends up in the dictation or a command. Copy its `orukeet`, `wake` and `split` lines from the log.
- Any command missed while dictating: was there a `pincer<` wake line?
- How often step 17's lost dictation happens in practice.
- False wake detections from step 35, with their scores.
- From section 13: which background sounds kept segments or commands open with the VAD, and the `mean` of `speech-end` lines for real speech, for soft speech and for background sound, to choose `earwig-vad-min-score`.
