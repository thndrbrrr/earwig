# Earwig manual

The [README](../README.md) covers installing Earwig, setting it up and everyday use, and the [tutorial](tutorial.md) (`M-x earwig-tutorial`) teaches it step by step. This manual is the full reference: every command and its details, how dictation is cleaned up, the speech server, all options, and writing commands of your own.

Earwig is made for writing structured text, prose and notes in Org and Markdown above all, not code: its targets are words, sentences, paragraphs, items and sections, and nothing in it knows a programming language's syntax.

## Contents

- [Recording](#recording)
  - [Keys or hands-free](#keys-or-hands-free)
  - [Keys](#keys)
  - [Push-to-talk](#push-to-talk)
  - [Streaming and provisional text](#streaming-and-provisional-text)
  - [Recording through Pincer](#recording-through-pincer)
  - [Telling speech from noise](#telling-speech-from-noise)
  - [Microphone and keyboard timing](#microphone-and-keyboard-timing)
  - [Checking the setup](#checking-the-setup)
- [Voice commands](#voice-commands)
  - [How a command is recognized](#how-a-command-is-recognized)
  - [Several commands in a row](#several-commands-in-a-row)
  - [Commands while dictating](#commands-while-dictating)
  - [Hands-free mode](#hands-free-mode)
  - [Editing: a verb and a target](#editing-a-verb-and-a-target)
  - [Formatting](#formatting)
  - [Headings and lists (Org and Markdown)](#headings-and-lists-org-and-markdown)
  - [Joining sentences](#joining-sentences)
  - [Replacing](#replacing)
  - [Moving, copying and wrapping](#moving-copying-and-wrapping)
  - [Moving and other editing](#moving-and-other-editing)
  - [Continuing somewhere else](#continuing-somewhere-else)
  - [Emacs and Org commands](#emacs-and-org-commands)
  - [Choosing from a list](#choosing-from-a-list)
  - [Fixing a misheard command](#fixing-a-misheard-command)
- [Dictation](#dictation)
  - [Cleanup](#cleanup)
  - [Spoken punctuation](#spoken-punctuation)
  - [Corrections](#corrections)
- [The speech server](#the-speech-server)
- [Commands of your own](#commands-of-your-own)
  - [Rules and helpers](#rules-and-helpers)
  - [Examples](#examples)
  - [Commands from earwig-contrib](#commands-from-earwig-contrib)
- [Customization reference](#customization-reference)
- [Troubleshooting](#troubleshooting)
- [Source files](#source-files)

## Recording

### Keys or hands-free

There are two ways to have Earwig listen, and they work together:

- **Hands-free**, the way Earwig is meant to be used: with `earwig-listen-mode` on, Earwig listens all the time for the **wake word**, "Zelda", and runs the command you say after it, without a key; "Zelda, continue" and "Zelda, stop dictation" start and end dictation. This needs [Pincer](https://github.com/thndrbrrr/earwig-pincer), a helper program that keeps the microphone open and spots the wake word on your computer. **Without Pincer there's no hands-free mode**; the keys do everything else, with sox. See [Hands-free mode](#hands-free-mode).
- **With the keys**, always: tap a toggle key to start recording and tap it again to stop, or hold a push-to-talk key while you talk. Pincer records, or sox when Pincer isn't installed; with sox the microphone is only open while you record.

The keys keep working in hands-free mode.

|                           | Hands-free mode                                                         | With the keys only                                                   |
|---------------------------|-------------------------------------------------------------------------|----------------------------------------------------------------------|
| Needs                     | Pincer                                                                  | Pincer, or sox                                                       |
| On with                   | `earwig-listen-mode` (turns `earwig-mode` on too)                       | `earwig-mode`                                                        |
| Microphone                | open all the time                                                       | open all the time when Pincer records; only while recording with sox |
| A command                 | "Zelda" and the command, pause                                          | tap Cmd-f, say it, pause                                             |
| Dictation                 | "Zelda, dictation" or "Zelda, continue …" ("continue this sentence", …) | tap Cmd-d, or hold the space bar                                     |
| A command while dictating | "Zelda" and the command, at any moment, when Pincer also records        | pause, then "Zelda" and the command                                  |
| Ending dictation          | "Zelda, stop dictation"                                                 | tap the key again, or "Zelda, stop dictation"                        |

**The wake word works with the keys too.** It's `earwig-wake-words` ("zelda"), and must be the word of Pincer's model. In hands-free mode Pincer hears it in the sound itself, whether you're dictating or not, so it needs no pause before it. With the keys only, or with sox, Earwig looks for it at the start of what it transcribes after a pause, once a key has started dictation ([Commands while dictating](#commands-while-dictating)).

### Keys

| Key                         | Tap                                                                | Hold                     |
|-----------------------------|--------------------------------------------------------------------|--------------------------|
| Cmd-d, keypad 0             | start dictation; tap again to stop                                 |                          |
| Cmd-f, keypad Enter         | start a voice command; it runs at a pause, or tap again           |                          |
| Cmd-e, keypad `.`           | correct the word before point (or the region) and remember the fix |                          |
| Space, with push-to-talk on | types a space                                                      | dictate until you let go |
| C-g, while recording        | cancel a command, or dictation that doesn't stream                 |                          |

The voice keys are in two options, each a list of `(KEY . MODE)` with MODE `dictate` or `command`. Set them with `setopt` or Customize.

- **`earwig-toggle-keys`**: tapped, the key starts recording, and tapped again stops it. These are Cmd-d (F7 on Linux) and keypad 0 for dictation, Cmd-f (F8) and keypad Enter for commands.
- **`earwig-push-to-talk-keys`**: held down, the key records until you let go. This is the space bar for dictation, and it's off until you turn on push-to-talk.

The correction keys are in `earwig-correct-keys`: Cmd-e (F9 on Linux) and keypad `.`. On Linux the desktop keeps the Super key, Emacs's name for Cmd, for itself, so the function keys take its place; where a Cmd key comes up below, read its function key. The keypad keys work with NumLock on or off. The commands `earwig-dictate` and `earwig-command` do the same as the voice keys for a key of your own, bound in any keymap, or from `M-x`: tapped they toggle, held they record until you let go.

### Push-to-talk

```elisp
(setopt earwig-push-to-talk t)
```

Then holding the space bar dictates until you let go. Tapped, it still types a space, and it only dictates where it types: in Dired, for one, it does what it always does. Push-to-talk depends on how the keyboard repeats (see [Microphone and keyboard timing](#microphone-and-keyboard-timing)).

The space bar only dictates, but you can give commands without letting go of it: say "Zelda" and a command, and carry on dictating (see [Commands while dictating](#commands-while-dictating)).

Any key can push to talk, and a key in both lists does either: tapped it toggles, held it records until you let go. A push-to-talk key that doesn't type does nothing when tapped. For instance, to also dictate by holding Cmd-d and give commands by holding F6, and leave the keypad alone:

```elisp
(setopt earwig-push-to-talk      t
        earwig-push-to-talk-keys '(("SPC" . dictate) ("s-d" . dictate) ("<f6>" . command))
        earwig-toggle-keys       '(("s-d" . dictate) ("s-f" . command))
        earwig-correct-keys      '("s-e"))
```

### Streaming and provisional text

- **Streaming** (`earwig-streaming`, on by default): text appears while you talk, provisional (grey) until a pause, then final. A command after the wake word shows in blue in the echo area. sox and Pincer both stream (see [Recording through Pincer](#recording-through-pincer)); with it off, dictation is transcribed when you stop.
- **Typing over provisional text:** in dictation started with a tap, pressing a key while provisional text shows puts it in as it stands, and the key does what it does after it. Punctuation you type (`. , : ; ! ? … — – -`, in `earwig-stream-flush-punctuation`) replaces the period or comma the text ends with, so `,` after "Hello there." gives "Hello there,". Typed right after any dictation you haven't edited, streamed or not, it does the same. The space bar as a push-to-talk key does this too, so tapping it ends the segment with a space. What you say next is transcribed on its own. Dictation pushed to talk waits for the final text as usual, and so do the other voice keys, a click, and a command after the wake word. `earwig-stream-flush-on-key` turns this off.

### Recording through Pincer

[Pincer](https://github.com/thndrbrrr/earwig-pincer), the helper program [hands-free mode](#hands-free-mode) needs, records what you start with the keys too, hands-free mode on or not. `earwig-recorder` is `auto` by default: it records with Pincer when it finds the program of `earwig-pincer-command`, and with sox otherwise. That's `earwig-pincer` on `exec-path` by default; the README's setup installs Pincer in `~/.local/share/earwig-pincer` and gives its path:

```elisp
(setopt earwig-pincer-command '("~/.local/share/earwig-pincer/.venv/bin/earwig-pincer"))
```

To have sox record while Pincer only listens:

```elisp
(setopt earwig-recorder 'sox)
```

- It runs while `earwig-mode` is on, keeping the microphone open, so recording starts the moment you press a key, where sox takes 0.2 to 0.5 s. It also keeps the audio from just before: a recording starts `earwig-pincer-key-pre-roll` seconds (0.25) before it was started, so a word begun as the key went down isn't cut.
- It streams, as sox does, and records commands and dictation that doesn't stream.
- It records `earwig-input-device`: a name, or part of one, as `earwig-pincer --list-devices` lists them. A change takes effect when Pincer next starts (turn `earwig-mode` off and on).
- sox isn't needed then. With `auto`, sox records while Pincer is stopped (`M-x earwig-pincer-stop`), and when Pincer exits or can't start: Earwig says so, with why, and records with sox until `M-x earwig-pincer-start`. `(setopt earwig-recorder 'pincer)` records only with Pincer. `M-x earwig-check-setup` checks whichever records.
- It tells speech from other sound with a voice activity detector (VAD), Silero VAD, and says where speech starts and ends; Earwig goes by that rather than by how loud the sound is. See [Telling speech from noise](#telling-speech-from-noise).

### Telling speech from noise

Pauses end segments and commands, and speech keeps dictation from stopping by itself, so Earwig has to tell speech from other sound. It does that one of two ways, depending on what records:

| | sox, or Pincer with `--no-vad` | Pincer, with its VAD (the default) |
|-|-|-|
| Speech is | sound `earwig-stream-speech-ratio` (3) times louder than the background noise, for `earwig-stream-speech-onset` (0.15 s) | what Pincer's VAD scores as speech, for its `--vad-onset` (0.12 s) |
| Music, TV, a fan | count as speech when loud: segments don't end, nor do commands, and dictation doesn't stop for silence | don't count, unless they're singing or talking |
| Sent to the speech server | the whole segment, from pause to pause | the speech, with `earwig-vad-margin` (0.3 s) before and after it |
| Settings | `earwig-stream-speech-ratio`, `earwig-stream-speech-onset`, `earwig-stream-noise-floor` | `earwig-vad-min-score`, `earwig-vad-margin`, and Pincer's `--vad-*` options in `earwig-pincer-command` |

The pauses themselves (`earwig-dictation-pause`, `earwig-command-pause`, `earwig-unfinished-command-pause`, `earwig-dictation-silence-timeout`) are the same either way, counted from where the speech ended.

- With Pincer, the VAD only applies to what Pincer records. A command after the wake word always is; with `earwig-recorder` set to `sox`, dictation and commands started with a key aren't.
- Speech the VAD wasn't sure of, a mean score below `earwig-vad-min-score` (0.5), counts as noise. With `earwig-log` on, the `pincer<` lines show each `speech-end` with its `mean`; lower the setting if quiet speech is lost, or set it to nil to count all of it.
- Singing and talking on TV are speech to the VAD too, so a command over a song with vocals still ends only when the song pauses, and the lyrics may show in its preview.
- To go back to the loudness test with Pincer, add `"--no-vad"` to `earwig-pincer-command`. A Pincer older than its VAD gives the loudness test too.

### Microphone and keyboard timing

**Microphone.** Earwig records from the input chosen in the system's sound settings. To pick another, set `earwig-input-device` to its name. With Pincer, that's a name as `earwig-pincer --list-devices` lists them, or part of one. With sox, it's as its audio driver names it:

```elisp
(setopt earwig-input-device "Display Audio")  ; macOS: a CoreAudio input name
(setopt earwig-input-device "alsa_input.usb-Blue_Yeti-00.analog-stereo")  ; Linux: a PulseAudio source
```

- macOS asks for microphone access the first time Emacs records. If it was denied, allow Emacs under System Settings › Privacy & Security › Microphone.
- On Linux, sox records through PulseAudio, which PipeWire serves too, or through ALSA without a sound server (`earwig-audio-driver`); on Debian and Ubuntu, its drivers are the packages `libsox-fmt-pulse` and `libsox-fmt-alsa`. If the microphone records only silence, check it isn't muted or turned down, e.g. with pavucontrol. An Emacs from Flatpak or Snap may not be able to run Pincer or sox.

**Keyboard.** Push-to-talk tells a held key from a tap by the key repeating, so it depends on the keyboard settings. The defaults of `earwig-hold-*` are on the safe side: they suit a repeat that starts within about 1.1 s and comes every 100 ms or faster, which takes in what macOS, GNOME, KDE and X11 start with. Faster settings let smaller `earwig-hold-*` values notice a hold, and its release, sooner; `earwig-check-setup` reads the settings and suggests the values.

On **macOS**:

- Holding a key must repeat it rather than show the accent menu:

  ```sh
  defaults write org.gnu.Emacs ApplePressAndHoldEnabled -bool false
  ```

- Key repeat is in System Settings › Keyboard, or:

  ```sh
  defaults write -g InitialKeyRepeat -int 15   # 250 ms until repeat, the shortest in System Settings
  defaults write -g KeyRepeat -int 2           # then every 33 ms, the fastest
  ```

  These take effect after logging out and in again; the press and hold setting only needs Emacs restarted.

On **Linux**, key repeat is in the desktop's keyboard settings. On GNOME, or under X11:

```sh
gsettings set org.gnome.desktop.peripherals.keyboard delay 250
gsettings set org.gnome.desktop.peripherals.keyboard repeat-interval 30
xset r rate 250 33                           # X11: 250 ms, then 33 a second
```

`earwig-check-setup` reads it from GNOME or KDE under Wayland, and from the X server under X11. On other Wayland desktops it can't: measure with `(setq earwig-hold-debug t)`.

**Timing.** To fit the timing to your keyboard and microphone:

```elisp
;; Holding a key: these suit the fastest key repeat, 250 ms then every 33 ms
(setq earwig-hold-initial-window  0.4
      earwig-hold-repeat-max      0.07
      earwig-hold-release-delay   0.15
      earwig-hold-typing-repeats  3)

;; Streaming: pauses and speech depend on the microphone, the rest on the CPU.
;; The -speech- and -noise- settings are for sox, see "Telling speech from noise"
(setq earwig-dictation-pause             1.5
      earwig-stream-speech-ratio         3.0
      earwig-stream-speech-onset         0.15  ; shorter sounds are noise
      earwig-stream-noise-floor          10
      earwig-stream-provisional-interval 1.0
      earwig-stream-provisional-share    0.5   ; of the server's time
      earwig-stream-max-segment          15)
```

### Checking the setup

```
M-x earwig-speech-server-start     ; with earwig-speech-server-command; Orukeet takes up to ~20 s to load
M-x earwig-check-setup
```

`earwig-check-setup` records half a second from the microphone and sends it to the server, so it catches a wrong device name, a missing microphone permission or sox driver, and a server that's down, besides the keyboard settings. When it can't record from `earwig-input-device`, it lists the input devices there are, and when the microphone is all but silent, it says so. Press `g` in its report to check again.

On macOS it reads the press-and-hold setting of the app `org.gnu.Emacs`; for an Emacs built with another bundle identifier, set `earwig-check-app-id` to it, and use it in place of `org.gnu.Emacs` in the `defaults` command above.

## Voice commands

### How a command is recognized

- Tap Cmd-f (or keypad Enter), or use another key with the mode `command`, and say the command. Pause when you're done, or tap it again: recording stops after `earwig-command-pause` seconds of silence (1.5) once what you've said is a complete command (or ends with "cancel"). To stop commands only with the key, set `earwig-command-key-stops-at-pause` to nil. Earwig transcribes it as you speak to tell, and runs it as heard then. After "go to line" without its number, or a chain ending in "and then", it waits longer, `earwig-unfinished-command-pause` (3 s), before giving up. The same pauses end a command after a wake word, outside dictation or in it. Commands that take any words, like "select WORDS", are complete after the first word, so don't pause inside those. All of what you say has to read as commands; case and punctuation don't matter, and if it doesn't read as said, your `earwig-corrections-commands` are applied and it's tried again (all your corrections apply to every transcription anyway). **A verb heard in another form** reads as the command's: "stopped dictation", "continued", "scratched that", "undid that", "copied last word", and for verbs of two words "title cased", "titlecased" or "title-cased". **Two words heard as one** read as the two, when both are words the commands have: "deletelast word", "selectlast sentence". Both work for your own commands too: "wrote it down" for your "write it down", "websearch owls" for "web search owls". Only the first word of a command (and of each after "and then") is changed, only to a word the commands have, and only when what you said doesn't read as it is, so "select stopped" still selects "stopped". "what can I say" lists the commands.
- While dictating, say "Zelda" and the command: see [Commands while dictating](#commands-while-dictating).
- Each change a command makes is one undo step.
- Say several commands in a row and they run one after another: "select last sentence cut that go to bottom paste". "and then" between them is optional: "format bold results and then select the last sentence and then cut that". Each is its own undo step, and the chain stops at one that fails. A command that prompts, like "search", waits for you to answer before the next one runs. See [Several commands in a row](#several-commands-in-a-row) for how Earwig tells where one ends.
- While you say a command with a command key, the echo area shows what Earwig has heard so far, about every second: "▶ select last sentence ▶ cut that", the commands it chains in blue, and what isn't (yet) a command in grey. It runs when you stop, as before. The wake word said out of habit is dropped, here and when it runs. `earwig-command-preview` turns this off.
- Changed your mind, or misheard? End with "cancel" or "never mind" ("select last sentence and then cut that, never mind") and nothing runs; the preview strikes the commands through. This works after the wake word while dictating too, and nothing is dictated then either. The words are in `earwig-cancel-words`. With a tapped command key, C-g while recording cancels too.

### Several commands in a row

Commands are found in what you say without anything between them. Often there's only one way to read it, as in "select last sentence cut that go to bottom paste". Where words can be read more than one way, as in "select budget cut that" (select "budget cut that", or select "budget" and then cut that), Earwig picks each command when its turn comes, against the buffer as the commands before it left it, by these, in order:

1. Words to find must be in the buffer, numbers must make sense, and "replace" must have something to replace. So "select budget cut that" selects "budget" and cuts it, unless "budget cut that" is in the buffer.
2. Words that can't be checked, as "search" and "switch to" take, run to the end, or to "and then": "search budget go to top" searches for all of it, "search budget and then go to top" doesn't.
3. "and then" splits commands where it can. Only where nothing else reads is it words, as in "replace and then with so".
4. A pause, where Orukeet writes a period or comma, goes between commands: "Select budget. Cut that." is two commands even when "budget cut that" is in the buffer.
5. The fewest commands.
6. Your commands before Earwig's, so yours can take over a phrase of Earwig's.
7. The fewest words to find, so "select last two words" are the two words before the cursor, not those words wherever they are; and "replace one with two in this paragraph" replaces in the paragraph.
8. Words split as early as possible: "replace tea with milk with coffee" replaces "tea" if it's there.

If none of them works, the best of the rest runs, to say why: "No "budget" here".

### Commands while dictating

You never have to leave dictation to give a command, or a chain of them. While you dictate, say "Zelda" and the command, pause, and carry on:

> …and that's the plan. Zelda, select last sentence and then format bold. *(pause)* Next, the budget…

- This works at every pause (`earwig-dictation-pause`, 1.5 s by default), with any dictation key, tapped or held. It needs streaming; without it, only a recording that starts with the wake word is a command. In [hands-free mode](#hands-free-mode), with Pincer recording too, there's no need to pause before the wake word; otherwise, pause before it.
- Once what you've said after the wake word is a complete command, it runs after `earwig-command-pause` (1.5 s) of silence, as its provisional text has it, without being transcribed again. While it isn't, it ends as dictation does, after `earwig-dictation-pause`, as "Zelda" may just begin a sentence. `(setopt earwig-wake-word-commands-end-at-pause nil)` has commands end as dictation always, transcribed once more before they run: a little slower, but heard more carefully.
- As soon as Earwig hears the wake word, what you say after it shows in the echo area, in the color of CMD in the mode line (blue), so you can tell a command is coming, and the mode line shows ▶ CMD until the command has run and dictation carries on with ● REC. `earwig-provisional-command` gives the text a face of its own.
- Provisional text starts with the icon from the mode line, where it will go: the red ● of REC for dictation, the blue ▶ of CMD for a command. For a command, ▶ takes the place of the wake word, and goes between the commands, in place of "and then" too: "Zelda, select last sentence and then cut that" and "Zelda, select last sentence cut that" both show as "▶ select last sentence ▶ cut that". `earwig-recording-icon`, `earwig-command-icon` and `earwig-provisional-chain-mark` change them, in the mode line too; `earwig-provisional-icons` turns the icons off in provisional text.
- A command's provisional text shows in the echo area, as with a command key, keeping the buffer for dictation only. To show it in the buffer instead, where the dictation goes: `(setopt earwig-provisional-command-display 'buffer)`.
- The wake word is never dictated, nor what you say after it: if that isn't a command, Earwig says so ("No voice command for …"), as in hands-free mode. That holds wherever Orukeet writes "Zelda" in dictation, also mid-sentence when Pincer didn't hear it: what's before it goes in, and the command after it runs then. To dictate the wake word itself, say "literal" before it ("literal Zelda" gives `Zelda`), or turn `earwig-wake-word-commands` off.
- What only writes forward, where you're dictating, needs no wake word: spoken punctuation, "new line", "new paragraph", and in Org and Markdown "new heading" and "new item" (see [Headings and lists](#headings-and-lists-org-and-markdown)). Everything that changes what's already there, moves, or runs something does.
- Dictation follows point. After "Zelda, go to top", or after you click somewhere else, what you say next goes there, even mid-sentence. What you'd already said before you moved still goes where you said it, where its provisional text showed. Leaving evil's insert state, which moves point back a character, doesn't count as moving.
- A command runs where you started it: a click while you say it, or before it has run, doesn't move it, and dictation goes on where the command leaves point. The same outside dictation. If the command turns out not to be one, the click counts.
- Each stretch of dictation between commands, or before you move, is one undo step. "scratch that" takes back less: what you said since the last pause.
- The wake words are in `earwig-wake-words` ("zelda"), one or several, each one or more words: the words of Pincer's model, see [Hands-free mode](#hands-free-mode). To have a dictation key only ever dictate, turn it off: `(setopt earwig-wake-word-commands nil)`.

### Hands-free mode

In hands-free mode, a wake word gives a command without a key, as with a smart speaker:

> Zelda, delete last word.

It needs [Pincer](https://github.com/thndrbrrr/earwig-pincer), a helper program that keeps the microphone open and listens for the wake word with openWakeWord, using a few percent of one core; the speech server only transcribes once it hears the wake word. Without Pincer, use the keys (see [Keys or hands-free](#keys-or-hands-free)). With Pincer installed as the README's setup does, which also has it record (see [Recording through Pincer](#recording-through-pincer)), turn hands-free mode on with `earwig-listen-mode`, as the README's configuration does:

```elisp
(earwig-listen-mode 1)
```

- `earwig-wake-words` are the wake words, as they're transcribed: "zelda", the word of Pincer's model. With another model (`earwig-pincer-model`), set them to its words, as `'("hey jarvis")` for openWakeWord's hey_jarvis. They're the same words that give a command while dictating. Earwig doesn't check that they match the model. Turning hands-free mode on says which words it listens for.
- Outside dictation, the command is recorded from 1.5 s before the wake word was heard (`earwig-pincer-pre-roll`), so the wake word and what follows are all there however quickly you say them; what was said before the wake word is dropped. It's then a command as one given with a command key: shown in the echo area as you say it, and run at the pause after it, once it's complete (`earwig-command-pause`, or `earwig-unfinished-command-pause` while it isn't). C-g cancels it.
- While dictating, with Pincer as the recorder too (the default once it's set up), the wake word gives a command at any moment, without a pause before it: "…and that's the plan Zelda select last sentence format bold". What you said before the wake word goes in as dictation before the command runs, and the command shows in blue in the echo area. Earwig tells them apart by the wake word in the transcription, so they're transcribed together, as Orukeet hears words best whole and in context. If it hears the wake word as something that sounds like it, as "sell the" for "Zelda" or "hay Jarvis" for "hey jarvis", the commands the text ends with are the command, and the sound-alike is dropped. With a short pause before the wake word, the dictation is cut there and goes in at once, as its provisional text shows it if that covers all of it (`earwig-wake-word-keeps-provisional-text`). It runs at the pause after it, once complete, as heard; if it isn't complete, it waits `earwig-unfinished-command-pause` before trying. Anything that isn't a command after the wake word isn't dictated: Earwig says so, with only its first words (`earwig-message-command-words`, 8), as it may be dictation that a wake word heard by mistake took for a command: `No voice command for "so I went to the shop and then…" [14 more words not shown]`. The brackets tell it from a command heard cut short; "fix command" still has all of it. If the dictation before ran into the wake word, what's caught with the command still goes in as dictation.
- **Hands-free from start to end:** "Zelda, continue this sentence" starts dictating there, and "Zelda, stop dictation" ends it, after the rest of what you said has gone in; the wake word still works after that. See [Continuing somewhere else](#continuing-somewhere-else).
- Say the wake word again during such a command to start the next one: the command said so far runs if it's complete and is dropped if it isn't, so you can start over after a slip. With `(setopt earwig-repeated-wake-word 'start-over)` it's always dropped.
- With sox recording your dictation (`earwig-recorder` set to `sox`), the wake word while dictating works only after a pause, as with the keys only: Pincer hears it, but can't cut sox's recording there. While Earwig transcribes a recording that has stopped, it does nothing.
- The microphone is open all the time, as the orange indicator on macOS shows. Turning `earwig-listen-mode` off closes it, unless Pincer is also the recorder; turning `earwig-mode` off always does, and turns hands-free mode off too. `M-x earwig-pincer-stop` stops Pincer and closes it even then, and Pincer stays stopped until `M-x earwig-pincer-start` or `earwig-listen-mode` starts it again. Meanwhile Earwig records with sox, with `earwig-recorder` set to `auto`; set to `pincer`, it can't record. Pincer starts with `earwig-pincer-command` as it is then, so a new model or options take effect without restarting Emacs. Turning hands-free mode on turns `earwig-mode` on. Audio stays on your computer. A Bluetooth headset switches to its low-quality call profile while the microphone is open.
- The model is `earwig-pincer-model`, "zelda", which Pincer downloads the first time it's used. openWakeWord's pre-trained models, English phrases such as "hey_jarvis" and "alexa", work too, with their words in `earwig-wake-words`; a wake word of your own needs a model trained for it, as a file: `(setopt earwig-pincer-model "~/models/my-word.onnx")`.
- `earwig-pincer-threshold` is the score at which Pincer takes a sound for the wake word: nil for the model's own, 0.025 for zelda and 0.5 for the others. Raise it if other words set it off, lower it if it misses the wake word; `earwig-log` shows each wake word's score. `--model` and `--threshold` in `earwig-pincer-command` take the place of either.
- The mode line shows a grey ▷ MIC while Earwig listens for the wake word, from when Pincer is ready until hands-free mode is off; ● REC, ▶ CMD and … STT take its place while Earwig records or transcribes. `earwig-listening-icon` and the face `earwig-mode-line-listening` change it.
- Starting Pincer says so in the echo area, with the whole command it runs. `M-x earwig-pincer-log` shows what it writes to stderr; with `earwig-log`, the JSON lines Earwig and Pincer send each other are in the log, see [The log](#the-log).

### Editing: a verb and a target

Every verb works on every target: "select last two words", "delete that", "capitalize deadline", "cut because through Friday".

| Verb       | Also said as                 | Does                                       |
|------------|------------------------------|--------------------------------------------|
| select     |                              | selects it (evil: a visual selection); "deselect", "unselect" or "clear selection" deselects |
| delete     |                              | deletes it, tidying the spaces left behind; punctuation left at the start of a sentence goes too ("delete yeah" in "Yeah! Igor…" leaves "Igor…"), and if it started the sentence with a capital, the next word takes it |
| cut        |                              | the same, into the kill ring               |
| copy       | yank                         | copies it to the kill ring                 |
| capitalize | cap                          | first letter of each word upper case       |
| uppercase  | upper case, upcase, all caps |                                            |
| lowercase  | lower case, downcase         |                                            |
| title case |                              | title case, small words stay lower case    |

| Target                                                  | Example                                                                    | Means                                                                                                    |
|---------------------------------------------------------|----------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------|
| nothing, region, selection                              | "uppercase", "cut the selection"                                           | the region or evil's visual selection; "select" alone needs one                                          |
| that, this, it                                          | "delete that"                                                              | the region, or else the text that went in last: your last dictation, or what a command put in after it  |
| [QUANTITY] UNIT [FILTER]                                | "select this sentence", "delete last three words", "the second paragraph with budget" | units of the buffer, see [Units, quantities and filters](#units-quantities-and-filters) below |
| PART in / of PART                                       | "the first word of the second sentence in the paragraph with moonbase"     | a part counted inside another, to any depth                                                              |
| the [whole] buffer or file, everything, all             | "copy everything"                                                          | the whole buffer                                                                                         |
| A through B, A until / till B, from A to / until / through B | "cut because through Friday", "copy from however until shown"              | from the nearest A that has a B after it to the end of the first such B                                  |
| TARGET through TARGET, from TARGET to TARGET            | "select the second sentence through the end of this paragraph", "rewrite from other through the end of that sentence" | from the start of the first to the end of the second, whichever comes first in the buffer; the second is looked for from the first, so "that sentence" is the one with "other" in it |
| any other words                                         | "capitalize emacs lisp"                                                    | the nearest place those words appear                                                                     |
| [the] word / the words WORDS                            | "wrap the word this in single quotes", "delete word it"                    | the same, for words that mean something else here, like "this", "that", "next" or "everything"           |
| the next / following / previous / preceding WORDS       | "select the next budget"                                                   | the nearest after or before point                                                                        |
| WORDS in PART                                           | "delete very in this paragraph", "format italic meow in the last two sentences" | every place WORDS are inside PART; for a command that acts on one place ("select", "go", "rewrite"), the nearest. A through B or the next WORDS in PART is the nearest |
| every / each WORDS [in PART]                            | "format bold every deadline in this section"                               | all of them                                                                                              |
| the start / beginning / end of TARGET                   | "go to the end of the paragraph with budget"                               | the place right before or after it                                                                       |
| here, the cursor                                        | "delete from here to however", "select from because until the cursor"      | the word the cursor is in, all of it, or else where it is                                                |
| back to TARGET                                          | "rewrite back to middle", "delete back to the start of the sentence"       | from the cursor back to TARGET, with it; WORDS are the nearest before the cursor                         |
| from TARGET                                             | "rewrite from however", "delete from the start of the sentence" | the same as "back to TARGET"; with "to", "until" or "through" anywhere after "from" in the command, it's always a span, so "copy from simple to the end of the paragraph" copies up to the paragraph's end |
| until / till / up to TARGET                             | "delete until however", "rewrite up to the end of the paragraph", "delete till the end of the line" | from the cursor on to TARGET, with it; WORDS are the nearest after the cursor                            |
| to TARGET                                               | "delete to the end of the line", "select to the next heading"              | the same, but not to WORDS alone, as many phrases start with "to": "delete to do" deletes the words `to do`. Say "to the word …" for those |
| [the] rest of PART                                      | "rewrite the rest of the sentence", "delete rest of line"                  | from the cursor to the end of PART                                                                       |
| A and B                                                 | "delete very and really"                                                   | both, where "A and B" isn't in the buffer as words: "salt and pepper" stays one target if it's there     |
| both A and B, each of A B and C                         | "capitalize each of Monday Tuesday and Friday"                             | several, even where "A and B" is in the buffer; parts of them that overlap are one                       |

PART is any of these that names a part of the buffer, not words. In Org and Markdown, headings are parts too:

| Target                                                  | Example                                             | Means                                                                                                        |
|---------------------------------------------------------|-----------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| this heading, this headline                             | "title case this heading"                           | its title, without stars, TODO keyword, priority or tags                                                     |
| this section, this subtree                              | "move this section after the section with timeline" | the heading with everything under it                                                                         |
| the body of PART, the text under PART                   | "select the first sentence of the body of the heading with budget" | its own text: after the heading line and Org's planning line (SCHEDULED, DEADLINE) and drawers, up to its first subheading |
| everything under PART                                   | "delete everything under the heading with draft"    | its own text and its subheadings                                                                             |
| the subheadings [of PART]                               | "copy the subheadings of the heading with plans"    | its subheadings, with theirs                                                                                 |
| the parent heading, the parent headline                 | "uppercase the parent heading"                      | one level up                                                                                                 |
| this list, the list                                     | "go to the last item of this list"                  | the list the cursor is in: its items at the level of the one it's in, with their sub-items                   |

The PART of these names a heading or section: "this heading", "the section with budget", "the parent heading", "the second heading of this section".

#### Units, quantities and filters

A part of the buffer is a UNIT, with a QUANTITY before it and a FILTER after it, both optional: "the third through fifth words", "every item without a date", "the last sentence ending with Friday". Parts nest with "in" or "of" to any depth, each counted inside the next: "the first word of every item", "the sentence with moonbase in the second paragraph of the section with plans". After a filter only "in" joins, as "of" is often one of the words.

- **UNIT** is word, sentence, paragraph, line, heading (or headline), section (or subtree), item (or bullet), checkbox (an item with one) or link; singular or plural. Headings and sections are Org's and Markdown's; items (a list item with its sub-items) and links (an Org link, a Markdown link or a URL) are found in any buffer. Items and checkboxes move under each other either way, indented. A paragraph is lines of text between blank lines; a list is one, as is a heading's title. A deleted or cut line, item, section or paragraph of whole lines takes its newline with it.
- **QUANTITY**:

  | Quantity | Example | Means |
  |----------|---------|-------|
  | (none), this, the, current | "select this sentence" | the one around point |
  | (none), with a filter | "select the paragraph with budget" | the nearest one the filter lets through, in the window first, then in the whole buffer; for a plural, every one ("delete the paragraphs with budget") |
  | next / following, previous / preceding [N] | "copy next line", "select the next sentence with budget", "swap this section with the next section" | after or before point: headings and items at any level, sections at the level of the one you're in; inside a part, from point there |
  | last [N] | "delete last three words" | before point, the most common correction while dictating. With a filter or a part it counts from the end there instead: "the last sentence of this paragraph", "the last item with milk" |
  | first [N], second, third … twentieth, 21st, 42nd … | "capitalize the third word", "the first two items of this list" | counted from the start of where it counts, see below. "the first word" is the first of this sentence, not the next word |
  | second to last, next to last, penultimate, third from last, third from the end … | "select the second to last item of the section with tasks" | counted from the end |
  | ORDINAL through ORDINAL | "select the third through fifth words", "the second through the fourth paragraph" | from one to the other, either way round |
  | every, each, all [the] | "uppercase every heading in this section", "all paragraphs" | all of them; "all" alone is the whole buffer |

  N is a number in words or digits: "last three words", "the first 2 items".
- **FILTER** is with or containing, without, starting with, or ending with WORDS. The filter goes first, then the count: "the second paragraph with budget" is the second of the paragraphs with budget. Words match a word unit in part ("the word starting with moon" and "the word containing oon" find `moonbase`) and other units as whole words. A heading or section matches by its title; a link by its visible text or its URL ("the link ending with pdf").
- **Where they count.** Without a part, a unit counts in its natural container: a word in its sentence, a sentence or line in its paragraph (a list item's own text and a heading's title are paragraphs for this), an item or checkbox in its list, a heading or section in its parent's section (at the top, the buffer), a paragraph or link in the heading's own text, or the buffer where there are no headings. "Capitalize the third word" is the third word of this sentence. When a filter finds too few there, it looks further out, up to the buffer: from the paragraph to the heading's own text, its section, the sections around that, and the buffer. A part that's said is where it counts, without going further. Headings, sections, items and checkboxes are counted among their siblings: under "Plans" with A, B (B.1, B.2) and C, "the third heading" is C. With a filter, or "every", or "next" and "previous", they count at any level.
- **Several parts.** "the first sentence of every paragraph" is one sentence per paragraph, skipping paragraphs with too few. Units next to each other are one target ("the third through fifth words"); with a filter they're separate ones, which "delete" and the other verbs act on each of, and "select" can't take. An item counts its own text, not its sub-items: "the first word of every item" counts each item once.
- **"this" and "next" inside a part:** "this sentence in the second paragraph" works only if the cursor is in that paragraph, and "the next sentence in the second paragraph" is the first one after the cursor there.
- **Sentences** end where Emacs's sentence motion says they do. Emacs expects two spaces after a sentence unless `sentence-end-double-space` is nil, so for text with one space, set `(setopt sentence-end-double-space nil)`; otherwise a paragraph is one long sentence. A period inside emphasis, as in `*… wait.*`, ends a sentence too.
- **Last and next sentences.** The sentence the cursor is inside isn't the last or the next one: in `One. Two| three. Four.` "last sentence" (or "previous") is `One.` and "next sentence" is `Four.`. Right after a sentence's period it's the last one; just before it, the cursor is still inside it, so in `One. Two|.` "last sentence" is `One.`. The same goes for paragraphs: "next paragraph" inside one is the one after it, and "last paragraph" the one before, unless the cursor is at its end. "last word" leaves the punctuation after the word alone. In evil's normal state the character under the cursor counts as before point.

More about targets:

- **Words are found** ignoring case and the punctuation between them, so "end of file" also finds "end-of-file". Markup doesn't get in the way: "heading" is found in `_Some underlined heading_`, and "last word" there is `heading` without the underscore. An underscore or apostrophe between letters joins them, so `foo_bar` and `don't` are one word each, but `'go'` is the word `go` in quotes. The nearest is looked for in the window first, then in the whole buffer: one around point wins, then the closest before point, then the closest after.
- **"in"** only scopes when what follows names a part of the buffer; otherwise it's one of the words: "select log in screen". Where both read, as in "the sentence with sign in the second paragraph", the reading with fewer words to find is tried first, and the buffer settles it.
- **Several places,** as "every" and "and" give, are acted on together, in one undo step; cut or copied, they go into the kill ring together. "select" takes only one.
- **"next one", "previous one"** (or "next match") move on to the next or previous place a word target appears, after "select WORDS" or "go before/after WORDS"; or to the next or previous unit, after "go to", "go before/after" or "select" with a unit: after "go to the next heading", "next one" goes to the heading after that, and after "go to the item with milk", to the next item with milk.

### Formatting

"format STYLE TARGET" marks the target up, with any target from the table above: "format bold meow in the last two sentences", "format italic last word", "format underline from however until shown", "format code that". The style can go last too: "format that bold". Saying it again takes the style off again.

| Style                                              | Org                                             | Markdown           |
|----------------------------------------------------|-------------------------------------------------|--------------------|
| bold                                               | `*bold*`                                        | `**bold**`         |
| italic, italics                                    | `/italic/`                                      | `_italic_`         |
| underline, underlined                              | `_underline_`                                   | `<u>underline</u>` |
| code                                               | `~code~`                                        | `` `code` ``       |
| verbatim                                           | `=verbatim=`                                    | `` `verbatim` ``   |
| strike through, strikethrough, strike, crossed out | `+strike+`                                      | `~~strike~~`       |
| plain, normal, none                                | takes all markup off the target, also inside it |                    |

- Styles combine: "format bold" on italic text gives `/*text*/`.
- Markup goes around the text of each line, not its indentation, bullet, checkbox or heading stars, nor an Org heading's TODO keyword, priority and tags. A target over several list items or paragraphs is marked up item by item, as is one longer than the two lines Org's emphasis can span.
- Other modes have no formatting; `earwig-format-markup` says which markup each mode gets.

### Headings and lists (Org and Markdown)

| Say                         | Does                                                                                                                                            |
|-----------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| new heading [TEXT]          | a heading at the level of the one you're under, in it or in its body, after its subtree                                                         |
| new subheading [TEXT]       | one level deeper, as the last child                                                                                                             |
| new item, new bullet [TEXT] | the next item of the list you're in, after its sub-items, without a checkbox even in a list of them; outside a list, starts a `- ` list on the next line (also "new list", "start a list") |
| new sub item [TEXT]         | an item one level deeper                                                                                                                        |
| new checkbox [TEXT]         | an item with `[ ] `                                                                                                                             |
| new sub checkbox [TEXT]     | a checkbox one level deeper, as "new sub item" is an item one level deeper                                                                      |

**Checking them off:**

| Say                                   | Does                                                                                     |
|---------------------------------------|------------------------------------------------------------------------------------------|
| check [TARGET], check off [TARGET]    | checks its checkboxes: "check this item", "check milk", "check every checkbox in this section" |
| uncheck [TARGET]                      | unchecks them: "uncheck all", "uncheck the last two checkboxes"                          |
| toggle [TARGET]                       | checks them if the first isn't checked, else unchecks them; "every" toggles each on its own |

- Without a target: the checkboxes in the region, or else the item the cursor is in.
- A target's checkboxes are those of the items that start in it, with their sub-items: "check this item" checks it and its sub-items, "check this section" all in the section. Words, as "check milk", are the item they're in.
- In Org, Org's own toggling does it, so the `[1/3]` cookies follow, and an item whose sub-items are partly checked gets `[-]`. In Markdown and other modes, `[ ]` becomes `[x]` and back. An item without a checkbox stays as it is: "new checkbox" makes one.
- While a list to choose several from is open, "check N", "check all" and "uncheck all" are its own, see [Choosing from a list](#choosing-from-a-list).

Numbered lists go on numbering. Only "new checkbox" and "new sub checkbox" make a checkbox; "new item" never does, also not "new item under/before/after TARGET". While dictating, "new sub item" and "new sub checkbox" make a child of the item you're in without the wake word; as a command, "Zelda, new item under this item" or "Zelda, new checkbox under this item" does the same. TEXT goes in with a capital: "new heading next steps". In Org these use Org's own commands, so blank lines and numbering follow Org's settings; in Markdown they work on `#` headings outside code blocks and on `-`, `+`, `*` and numbered lists.

Elsewhere, and in any buffer for paragraphs, as commands:

| Say                                                                 | Does                                                                                                                                   |
|---------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------|
| new heading, item, checkbox, paragraph before / after / under DEST  | "new heading after the heading with budget", "new item before the item with eggs", "new checkbox under this item", "new paragraph before however"; then dictate it |
| add a heading, add an item, add a paragraph … (the same)            | "add an item under the item with eggs": a sub-item                                                                                     |
| new subheading under DEST                                           | a subheading, as the last one                                                                                                          |
| new item under HEADING                                              | an item at the end of the heading's own text: the list it ends with goes on, at its outer level; otherwise a `- ` list starts there     |
| go into DEST                                                        | to the end of a heading's own text, before its first subheading, to add to it: "Zelda, go into the heading with budget", dictate, "go back". "add to DEST" does the same and starts dictating, see [Continuing somewhere else](#continuing-somewhere-else) |

- DEST is one target, as in the tables above, not "every" or "and".
- A heading or item goes where "new heading" or "new item" would put one if you were at DEST, or right before it. "under" makes a subheading or sub-item, the last.
- "new heading after the heading with budget" makes the heading there when the buffer has a heading with "budget"; otherwise it's a new heading titled "After the heading with budget", as before.
- A new paragraph next to a paragraph, section or list item goes beside it; next to other words it splits their paragraph, with the new, empty one between. "under" a heading, it's at the end of the heading's own text.
- Going into a heading with no text of its own opens a line for it, after Org's planning line and drawers.
- The bare commands "next heading", "next item" and "next bullet" are gone: "the next heading" is a target, as in "select the next heading". Say "new heading" or "new item".

**In dictation** the same phrases work where they start a sentence, so pause before them: "That's all for now. New heading. Next steps. First we plan it. New item, buy milk. New item, call mum." gives

```org
That's all for now.
** Next steps
First we plan it.
- Buy milk
- Call mum
```

- The first sentence after "new heading" is the heading, without its period; the rest is its body. A single sentence after "new item" loses its period.
- It carries over pauses and dictations: "New heading.", then "Next steps.", then the body, each on its own, works the same.
- Like "new paragraph", these only write forward, where you're dictating, so they need no wake word. Commands that change what's already there, like "join last sentence", do.
- Mid-sentence, "we need a new heading here" stays words; so does "literal new heading". `(setq earwig-dictation-structure nil)` turns it off.

### Joining sentences

When a pause split a sentence in two, mend it without leaving dictation: say "Zelda, join last sentence". It works in any buffer.

| Say                                          | Gives                                                          |
|----------------------------------------------|----------------------------------------------------------------|
| join last sentence                           | "We went to the. Store today." → "We went to the store today." |
| join last sentence with comma                | "I think so. Then we go." → "I think so, then we go."          |
| join the last three sentences [with a comma] | three sentences become one                                     |

"join last two sentences" is the same as "join last sentence": the two become one. The sentence that follows loses its capital, unless it's "I", an acronym or a word your corrections put in. Sentences aren't joined across a blank line, or into a list item or heading.

### Replacing

| Say                         | Replaces                                                                     |
|-----------------------------|------------------------------------------------------------------------------|
| replace A with B            | the nearest A                                                                |
| replace the next / previous A with B | the nearest A after or before point (in PART, if one follows)       |
| replace every A with B      | every A in the buffer, or in PART: "replace every shark in this section with dolphin" |
| replace A with B in PART    | every A in PART: "in this paragraph", "in the last three lines", "in that"   |
| replace A in PART with B    | the same: "replace moonbase in the second paragraph with base"               |
| replace A with B everywhere | every A in the buffer                                                        |
| replace that with B         | the region itself, if there is one; otherwise the word "that"                |
| replace the word A with B   | the words A, even ones that mean something else in a target                  |
| replace PART with B         | the text of PART: "replace the second word with moon", "replace the last sentence with see you then" |

B takes A's capital ("Monday" → "Tuesday" at a sentence start), but the capital of "I", an acronym or a name only at a sentence start: "replace I with we" gives "we" mid-sentence. Replacing a part whose text ends in a period, question or exclamation mark keeps it, unless B has its own. PART is a part of the buffer from the tables above, not words. A and B may themselves contain "with": "replace the sentence with budget with we have no money" tries each way of splitting until one finds something to replace.

### Moving, copying and wrapping

| Say                                                                     | Does                                                                                                                       |
|-------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------|
| move TARGET before / after / under DEST, move TARGET to [the] start / end of DEST | "move last sentence after budget", "move this section under the heading with plans", "move the item with sharks after the item with Igor" |
| move TARGET to / into DEST                                              | the same as "under": "select the first two items of the section with interns", then "move that to the section with open questions" |
| copy TARGET before / after / under DEST, or to the start / end of DEST  | the same, leaving it where it was; "copy TARGET" alone copies to the kill ring, as before                                  |
| swap A with B                                                           | "swap Monday with Tuesday", "swap this section with the next section"                                                      |
| duplicate TARGET                                                        | a copy right after it: "duplicate this line"                                                                               |
| rewrite TARGET                                                          | deletes it and leaves the cursor there, to dictate in its place, starting dictation if it isn't going on: "Zelda, rewrite last sentence", keep talking, "go back"; "Zelda, rewrite the rest of the sentence", "Zelda, rewrite back to however" |
| put PAIR around TARGET, wrap TARGET in / into PAIR                      | "wrap last three words in quotes", "put brackets around that", "wrap from which until context in parentheses"              |
| remove the PAIR around TARGET, unwrap TARGET                            | "unwrap that" takes off the nearest quotes or brackets around it                                                           |
| replace the PAIR around TARGET with PAIR, change the PAIR around TARGET to PAIR | "replace the parentheses around as noted with dashes"                                                              |

- **What moves goes as what it is.** A section goes with its subheadings, their levels set for where it goes: beside a heading "before" or "after" it, as its last subheading "under" it. Whole lines and list items go as lines, indented like the item they go next to, or as its last sub-item "under" it; a numbered Org list is renumbered. A paragraph goes as a paragraph, and other text is spaced from the words around it, as dictation is.
- **DEST** is one target, not "every" or "and". "under" can also be said "as a subheading of" or "as a sub-item of", or "to" or "into". A selection of whole lines moves as lines, and as list items if it starts at one; a numbered list they leave numbers on from 1.
- **"that"** is then what went in, so a chain can go on with it: "duplicate the item with call mum and then replace mum with dad in that", "move the sentence with however to the end of this paragraph and then replace however with still in that". What went in flashes, for `earwig-flash-duration` seconds (1.5); `(setopt earwig-flash nil)` turns that off.
- **Swapping sections** swaps their levels too. "swap A with B" may have "with" in A or B; the buffer settles which "with" splits them, as for "replace".
- **PAIR** is quotes, single quotes, parentheses (or parenthesis, parens, brackets), square brackets, dashes or commas; "quote", "bracket" and "square bracket" work too. Quotes are typographic (“ ”) where the buffer already has some. Dashes and commas take the place of the spaces around the text, and none goes at the end of a sentence: "wrap as noted earlier in commas" gives "x, as noted earlier, y". The dash is `earwig-dash`, a spaced em dash by default. "unwrap" takes off only quotes and brackets; name dashes and commas to remove them. A quote or bracket that the text has only one of goes inside with it: "wrap last two words in parentheses" after `a "fireplace"` gives `(a "fireplace")`.
- Each is one undo step. "rewrite" keeps a list item's bullet or a heading's stars; "go back" returns to where you were.
- **"rewrite" deletes what "delete" deletes,** the punctuation the target ends with too: "rewrite the rest of the sentence" takes its period, as "rewrite last sentence" does. Dictate the punctuation you want in its place, "… period"; mid-line, the period Orukeet ends with is dropped, as anywhere you dictate. A target that stops short of the period, as "rewrite until boat", leaves it.
- **"rewrite back to TARGET" (or "rewrite from TARGET") deletes as backspace would,** from the cursor back to the start of TARGET, punctuation and spaces included, and nothing after the cursor: in `This is a simple sentence.| There's more.` "rewrite back to simple" leaves `This is a | There's more.` Dictate "great idea period" to end the sentence again; mid-line, the period Orukeet ends with is dropped, as anywhere you dictate.

### Moving and other editing

| Say                                         | Does                                                                                             |
|---------------------------------------------|--------------------------------------------------------------------------------------------------|
| go before TARGET, go after TARGET           | "go after budget", "go before budget in this paragraph", "go after this section"                 |
| go to PART                                  | its start: "go to the next heading", "go to the heading with budget", "go to the last item of this list", "go to the next link"; "next one" and "previous one" step on |
| go to the start / beginning / end of TARGET | "go to the end of the line", "go to the start of the paragraph with budget"                      |
| go back                                     | back to where point was before the last "go" (or "next one" after "go"); again, to where it went |
| paste                                       | the buffer's own paste, spaced from the words around it as dictation is; see below              |
| new line, new paragraph                     |                                                                                                  |
| scratch that                                | deletes the last dictation, up to the pause before it                                            |
| undo, redo                                  |                                                                                                  |

- **Cut and paste:** "cut last sentence and then go before mercy and then paste" puts the sentence there with a space on either side, as dictation would; "move last sentence before mercy" does the same in one. Lines cut or copied whole ("cut this line", "copy last two lines") go in as lines: before the line point is on, or after it when point is at the end of its text.
- **In evil,** paste goes after the cursor in normal state, but where "go before" or "go after" put it right after one of those. A visual selection is replaced. Lines cut or copied whole are line-wise for evil's own `p` and `P` too. Terminals get the paste as typed input, unspaced.

### Continuing somewhere else

"continue" goes somewhere and dictates there: it moves the cursor, as "go" would, and starts dictation once the command has run, as if you'd tapped a dictation key: tap one of `earwig-toggle-keys` to stop. Said while dictating, after the wake word, it moves where the rest of your dictation goes, and dictation goes on. "add to" and "add before / after" say the same.

With the cursor in the second of `One. Tw|o. Three.`:

| Say                                                 | Dictation goes                                          |
|-----------------------------------------------------|---------------------------------------------------------|
| continue [this] sentence, add to this sentence      | at the end of `Two`, before its period                  |
| continue last / previous sentence                   | at the end of `One`, before its period                  |
| continue next sentence                              | at the end of `Three`, before its period                |
| continue [this] paragraph, continue [this] line     | after `Three.`, as a new sentence                       |
| continue after this sentence, add after …           | between `Two.` and `Three.`, as a new sentence          |
| continue before this sentence, add before …         | before `Two.`, as a new sentence                        |
| continue at the start of this sentence              | before `Two`, in the sentence: "Honestly," gives `Honestly, two.` |
| continue, keep going, dictation, start dictation    | at the cursor                                           |
| continue where I left off                           | where your last dictation ended, in its buffer          |
| continue at [the] top / bottom / end                | at the start or end of the buffer                       |

**"dictation"** (or "start dictation") starts dictation at the cursor, as "continue" does.

**"stop dictation"** (or "stop dictating", "stop the dictation"), said while dictating after the wake word, ends the dictation once the commands with it have run, as tapping the key would: what you said before it goes in first. It chains as any command: "scratch that and then stop dictation". With "continue" in the same chain, it stops.

- **Any target** works, as "last" and "next" count for [targets](#units-quantities-and-filters): "continue the last sentence of this paragraph", "continue the paragraph with budget", "continue that" (the end of what you dictated last), "continue after budget".
- **"continue TARGET"** goes where "go into" does, to the end of its own text: a sentence's before its period (and inside closing quotes, brackets and emphasis: `"Go|."`), a list item's before its sub-items, a heading's before its subheadings. "continue at the start of / the end of TARGET" goes exactly there.
- **"continue after / before TARGET"** makes room for a new one next to it: a new paragraph, list item or heading, as "new paragraph after" makes, and a new line next to a line. Next to anything else, as a sentence or words, dictation goes right there, spaced as always.
- **The period stays.** Continuing a sentence, Orukeet's period at the end of what you say goes, and the sentence's own period ends it. A question or exclamation mark you end with takes its place: "or is it?" after `Is it two` gives `Is it two or is it?`.
- "go back" returns to where you were before "continue".

### Emacs and Org commands

| Say                                                           | Does                                                  |
|---------------------------------------------------------------|-------------------------------------------------------|
| save [file \| buffer]                                         | saves the buffer                                      |
| revert, reload [buffer \| file]                              | reverts the buffer from its file; with unsaved changes Emacs asks first, in the minibuffer. In Dired and the like, refreshes it. Not while dictating into it |
| close [buffer]                                                | kills the current buffer                              |
| comment that                                                  | comments the region or line                           |
| go to line N                                                  | "forty two" or 42; "go to line" waits for the number, where "go to the line" goes to the start of this one |
| go to [the] top, go to [the] bottom                           |                                                       |
| go to heading [NAME]                                          |                                                       |
| scroll down, scroll up                                        |                                                       |
| other window                                                  |                                                       |
| search [for] [TEXT]                                           |                                                       |
| switch to [buffer] [NAME]                                     | "switch to init dot el"                               |
| run command NAME                                              | runs an Emacs command: "run command org agenda"       |
| what can I say                                                | lists all commands, your own too                      |
| mark [it] done, toggle todo                                   | Org: the TODO state of the entry at point             |
| schedule [it] [for] today \| tomorrow \| next week \| on DAY  | Org: schedules the entry at point                     |
| open agenda                                                   | Org's agenda dispatcher                               |
| open the link with WORDS, open that link, open the link in TARGET | follows an Org link, a Markdown link or a URL     |
| focus on TARGET, narrow to TARGET                             | shows only it: "focus on this section"                |
| show everything, widen                                        | shows the whole buffer again                          |
| where is TARGET, show me TARGET                               | flashes it, scrolling there if it's out of sight; "show me everything" flashes the whole buffer |

"search", "switch to buffer" and "go to heading" use consult when it's installed; without it, isearch, `switch-to-buffer` and `imenu`.

### Choosing from a list

Some commands, as "fix command", open a numbered list at the bottom of the frame to choose from. While it's open:

| Say                                      | Does                                                           |
|------------------------------------------|----------------------------------------------------------------|
| choose N, number N                       | chooses it: "choose 2", "number two"                           |
| choose N and N ...                       | where several can be chosen, marks them, or unmarks marked ones: "choose 1, 3 and 4" |
| check N …, uncheck N …, toggle N …      | marks them, unmarks them, or either, as "choose" does          |
| choose all, check all                    | marks all                                                      |
| uncheck all, clear choices, choose none  | unmarks all                                                    |
| done, done choosing                      | takes the marked ones                                          |
| close choices                            | closes it, choosing nothing                                    |

"to", "too" and "for" are heard as 2, 2 and 4 there. Outside dictation the list's window is selected, so keys work too: a digit chooses (or marks) its item, RET the one at point (or takes the marked ones), SPC or m marks the one at point, a marks all, c unmarks all, q closes, and a click chooses or marks. While dictating it isn't selected, so dictation keeps going where it was; give the commands after the wake word.

Code of your own can use it too: `(earwig-choose TITLE ITEMS ACTION)` shows ITEMS, strings or `(LABEL . VALUE)`, and calls ACTION with the chosen value, in the buffer and window it was called from; with `:multiple t`, with the list of marked values. It returns at once, so it suits voice commands, which shouldn't wait in a prompt.

### Fixing a misheard command

When a command is misheard as something that reads as none, "No voice command for "sell it last sentence"", say "fix command" (or "fix that command", "learn command correction"), or `M-x earwig-fix-command`:

1. A list opens of the commands it may have meant, closest first, as "select last sentence", with the last item "Type it…" to type the one you meant instead. Say "choose 1".
2. The words that differ are what to learn, "sell it" → "select". Choose whether for that command only, for all commands, or not at all, just running it.
3. The command runs.

For that command only, a correction applies only if the command then reads as that one, so it can't make another command read wrong; for all, as `earwig-corrections-commands` do. Either way, only when what's said reads as no command, and never in dictation. They're kept in `earwig-corrections-commands-learned`, saved by Customize, where you can change or remove them; it works the same for commands of your own, without changing their patterns.

To fix one that hasn't failed yet, say it after "fix command", as it's misheard: "fix command sell it last sentence". `M-x earwig-fix-command` asks for it, starting from the last that read as none, so you can type it too.

Only the command's own words are learned, as "go to" in "go to line N" and the targets' words, as "sentence" or "last": not the free text it takes, as the number in "go to line forty" or the name in "find note Kat". For those, Earwig says so: correct them with Cmd-e, so they're right in dictation too. A command misheard as another command, which runs, can't be fixed this way: say "undo", and add an alternative to its pattern or to `earwig-corrections-commands`.

## Dictation

### Cleanup

Dictation drops "um" and "uh" (`earwig-filler-words`), applies your [corrections](#corrections), turns [spoken punctuation](#spoken-punctuation) into symbols, and fits the text to where it goes (capitals, spacing, punctuation). In a heading or list item it starts with a capital, and a heading or checkbox item gets no period unless you say "period" or it's more than one sentence. Words in `earwig-keep-capitalized` keep their capital mid-sentence. Dictated right before the period of a sentence, it ends with that period, or with the question or exclamation mark you end with instead; at the start of a sentence, text that doesn't end one leaves the next word without its capital ("Honestly," before `Two.` gives `Honestly, two.`).

It goes where point is, so click somewhere else and keep talking: the sentence you're saying ends where you moved.

### Spoken punctuation

Inside dictation these phrases become symbols; Orukeet's own punctuation around them goes ("tomorrow, period." becomes "tomorrow.").

| Say                                                             | Gives                        |
|-----------------------------------------------------------------|------------------------------|
| comma, period / full stop, colon, semicolon                     | `,` `.` `:` `;`              |
| question mark, exclamation mark / point                         | `?` `!`                      |
| ellipsis, dot dot dot                                           | `…`                          |
| open paren / close paren (also parenthesis)                     | `(` `)`                      |
| open bracket / close bracket (also square bracket)              | `[` `]`                      |
| open brace / close brace (also curly brace)                     | `{` `}`                      |
| open quote / close quote (also begin quote, end quote, unquote) | `"` `"`                      |
| open single quote / close single quote                          | `'` `'`                      |
| quote, single quote                                             | a quote that opens or closes |
| continue quote, continue single quote                           | `, "` with no capital after  |
| em dash                                                         | `—`                          |
| new line, new paragraph                                         | a line break, a blank line   |
| new sentence                                                    | a capital for the next word  |

- **Spacing:** punctuation and closing brackets attach to the word before; opening brackets to the word after; an em dash to both. The word after a sentence end or a break gets a capital.
- **Quotes:** an opening quote attaches to the word after, which gets a capital where the quote starts a sentence: at the start of one or after a comma or colon, as in `He said, “Go.”`. After a closing quote, the next word gets a capital only if a period ends the quote, so `“Go!” she said` stays lower case. "open double quote" is there too; for single quotes on "open quote", see `earwig-spoken-format`.
- **Dialogue:** "quote" closes the quote open in the paragraph, or opens one: "quote fiddlesticks exclamation mark quote he snapped" gives `“Fiddlesticks!” he snapped`. "new sentence" gives the next word a capital: `“Fiddlesticks!” He snapped`. "continue quote" opens a quote again with no capital after it, and a comma before it in place of a period: "he said continue quote to tell you" gives `he said, “to tell you`. A closing quote has the punctuation inside: what you said, or else Orukeet's on either side of "quote" (a question or exclamation mark, a period, or a comma), so "for her quote" gives `for her.”`. Orukeet's punctuation between the words of a phrase, as in "continue, quote", doesn't matter. As "quote" is a word too, say "literal quote" for it.
- **Curly quotes:** quotes and apostrophes are curly (`“Don’t”`) where `electric-quote-mode` would curl what you type, as `earwig-curly-quotes` says, with the characters of `electric-quote-chars`.
- **Across a pause:** said on its own after a pause, "comma" replaces the period Orukeet ended the previous part with.
- **After a pause only:** "new line", "new paragraph" and "new sentence" count at the start of what you say after a pause, or after punctuation, said or Orukeet's, who writes one for a pause: "That's all, new paragraph", "Done period new line". Mid-sentence, "we need a new line here" stays words, as "new heading" does.
- **As a word:** "literal" before a phrase keeps it: "a literal period of time".
- **In terminals** punctuation works, but "new line" stays words, so it can't press Enter.
- **Code symbols:** hyphen, dash, underscore, slash, backslash, dot and tilde are also ordinary words, so they're off. To dictate "foo dot el" as `foo.el`:

  ```elisp
  (setq earwig-spoken-format
        (append earwig-spoken-format earwig-spoken-format-code))
  ```

- `(setq earwig-format-dictation nil)` turns it all off.

### Corrections

Cmd-e fixes a misheard word and remembers "wrong => right" in `earwig-corrections-learned`, saved by Customize and applied to every transcription from then on; with C-u it also fixes the rest of the buffer. Corrections of your own go in `earwig-corrections`, and those only for commands in `earwig-corrections-commands`; all are matched as whole words, ignoring case:

```elisp
(setopt earwig-corrections
        '(("Maggot" . "Magit")
          ("in it yell" . "init.el")))
(setopt earwig-corrections-commands
        '(("kut" . "cut")))       ; "Kut" stays a name in dictation
```

Command corrections apply only when the command as said matches none, so "find note Kut" still finds Kut. Misheard punctuation goes in `earwig-spoken-format` instead, as more phrases: that's for dictation only, and "literal" keeps one as words:

```elisp
(setopt earwig-spoken-format
        (append earwig-spoken-format
                '((punct "," "coma")
                  (punct ":" "colonel" "Colin"))))
```

"fix command" learns command corrections as you go, for one command or for all, see [Fixing a misheard command](#fixing-a-misheard-command). For a word misheard in a command of your own, an alternative in its pattern works too, as Earwig's own "mark done" accepts "dunn": `("mark" (| "done" "dunn"))`.

To see which words are misheard again and again, turn on [the log](#the-log): it has each transcription, as Orukeet wrote it and as Earwig made of it.

## The log

To find out why something was misheard, a command was missed, or the wake word was handled wrongly, turn on the log, and `M-x earwig-show-log` to see it:

```elisp
(setopt earwig-log t)
```

Each line in *earwig-log* has the time and what it's about. Positions are seconds from the start of the recording ("@3.21s"), and a stretch of it is "[1.20s–3.51s]".

| Line | What it has |
|------|-------------|
| `pincer<`, `pincer>`, `pincer` | Pincer's events as it wrote them (a `wake` with its score and position, `speech-start` and `speech-end` with where the speech is and how sure the VAD was), what Earwig sent it, and Pincer starting and exiting |
| `record` | A recording starting (dictation or command, by key or wake word, the recorder, where it goes), the microphone going live, and stopping: how much audio, and for a command, whether it was complete or unfinished after how long a pause |
| `orukeet` | Each request to the speech server, what for (a segment, provisional text, a command's preview, a whole recording), how much audio, how long it took, and its answer word for word, before any cleanup |
| `cleanup` | Each step of the cleanup that changed that answer, before and after: filler words dropped, each correction applied (`earwig-corrections`, and `earwig-corrections-commands` with whether the command needed them), spoken punctuation and formatting, what was taken from the text before it ("tomorrow." losing its period to a "comma"), fitting it to where it goes (capitals, spaces, a period dropped), and a correction across two segments |
| `segment` | Streaming dictation cutting a segment, where and why (a pause, the longest segment, point moving, a command ending, the wake word, recording stopping), the background noise level then or that Pincer's VAD told the speech, the part sent without the silence around the speech, and whether it went in as its provisional text; segments dropped, and where point moved to |
| `wake` | The wake word: where Pincer heard it in the dictation, how far Earwig had measured, and whether it cut at a pause before it or made the whole segment the command; or why it was ignored |
| `split` | How a command after the wake word was told from the dictation before it: at the wake word, at the commands it ends with (and a sound-alike dropped), or not at all; the dictation and the commands |
| `heard` | Each transcription acted on, as Orukeet wrote it, and what it became in the end: the dictation as inserted, a command, or nothing |
| `command` | A command as its provisional text shows it, faces and all, where it ran, and what it said |
| `message` | What Earwig said about a command: cancelled, dropped, no voice command |

So for a segment of dictation there's an `orukeet` line when its transcription comes back, a `cleanup` line for each step that changed it, and a `heard` line with the end result. Provisional text and command previews get an `orukeet` line, but not their cleanup: it's the same as for the text that goes in.

The log keeps its last 2 MB or so.

## The speech server

The speech server is a separate program that does the transcribing; Earwig doesn't include or install one. Earwig sends each recording to `earwig-speech-server-base-url` (`http://127.0.0.1:18178` by default), and needs a server there that:

- answers OpenAI's `POST /v1/audio/transcriptions`, with `file`, `model` (`earwig-speech-server-model`, `"orukeet"`) and `response_format=text`, with the transcription as plain text;
- only listens once it's ready to transcribe, as Earwig takes a listening server for a ready one.

Orukeet's `local_server.py` is such a server; the README's setup installs it. Orukeet's [local server guide](https://github.com/Oruk-AI/orukeet/blob/main/examples/local-server.md) has more on it. The server listens on port 8000 unless told otherwise, a common local port, so the README's configuration starts it with `--port 18178`, the port of `earwig-speech-server-base-url`.

**Started by Earwig.** With `earwig-speech-server-command` and `earwig-speech-server-directory` set, `M-x earwig-speech-server-start` runs the server as a subprocess of Emacs. `M-x earwig-speech-server-stop` stops it again, asking it to shut down and killing it after `earwig-speech-server-stop-timeout` seconds (10), and `M-x earwig-speech-server-toggle` does either; `M-x earwig-speech-server-log` shows its output. Turning on `earwig-mode` starts it, in the background, unless something already answers at `earwig-speech-server-base-url`; Orukeet takes up to about 20 seconds to load. With `earwig-speech-server-autostart` nil it doesn't, and dictating while no server answers offers to start it.

**Started by you.** Or leave `earwig-speech-server-command` unset and start the server yourself, at login with launchd on macOS or a `systemd --user` unit on Linux, for one; Earwig uses whatever listens at `earwig-speech-server-base-url`. From its directory, that's:

```sh
.venv/bin/python local_server.py --installation installation.json --port 18178
```

## Commands of your own

Voice commands, Earwig's and yours, are rules of a [phony.el](https://github.com/ErikPrantare/phony.el) grammar. Define yours with `phony-defun`: a name, a pattern of words, an optional docstring, and the body that runs.

```elisp
(with-eval-after-load 'earwig
  (phony-defun my/toggle-margins ("toggle" (? "the") (| "margin" "margins"))
    "Toggle the margins."
    (call-interactively #'olivetti-mode))

  ;; "find note emacs" opens find-file with "emacs" filled in
  (phony-defun my/find-note ("find note" (? (name earwig-text)))
    "Find a note."
    (earwig-with-input (earwig-downcase-first-word name) #'find-file)))
```

A pattern is words in quotes, `(? …)` for what's optional, `(| …)` for one of several, `(seq …)` for several in a row, `(+ …)` and `(* …)` for repeats, and other rules, by name. `(name RULE)` passes what RULE matched to the body as `name`. Phony's README has the details, and its own rules, as `word` and `phrase`.

- Commands are found in what's said without "and then", as Earwig's are, and your commands win over Earwig's for the same words, so they can take over one of its phrases.
- "what can I say" lists yours after Earwig's, from their patterns, with the first line of the docstring.
- Phony matches words: no regexps. Case doesn't matter, and punctuation is gone before a command is read.
- Before 0.3.0 commands of your own were regexps in `earwig-extra-commands`. That's no longer used: rewrite each as a `phony-defun`, as the examples below do for the earlier examples. Earwig warns once if it's still set.

### Rules and helpers

Rules of Earwig's to use in your patterns:

- `earwig-text` – Any words, as for a search or a name. They can't be checked, so they run to the end of what's said, or to "and then".
- `earwig-words` – Words to find in the buffer. Earwig prefers a reading where they're there.
- `earwig-number` – A number, in digits or words, see `earwig-parse-number` below. Its value is the number; a reading where it isn't one is only chosen to say so.
- `earwig-part` – A part of the buffer, named as the editing commands' targets are: "last two sentences", "this paragraph", "that", "the whole buffer", "the second sentence of the paragraph with budget". `earwig-part-range` makes it `(BEG . END)`.
- `earwig-unit` – A unit, singular or plural, as "paragraphs"; its value is the singular, `"paragraph"`. `earwig-ordinal` is an ordinal, "second" or "21st" or "third to last", as `(N . FROM)`, FROM `start` or `end`.
- `earwig-target` – What an editing verb acts on: a part, or words to find, "A through B", "WORDS in PART", "every WORDS", "A and B", "the end of TARGET", "TARGET through TARGET". `earwig-target-ranges` makes it a list of `(BEG . END)`, and signals a `user-error` if it isn't there; `earwig-target-range` gives the one `(BEG . END)`, and signals one if it's several places too.
- `earwig-destination` – Where to put something: "before TARGET", "after TARGET", "under TARGET", "to the start of TARGET", "to the end of TARGET". Its value is `(KIND TARGET)`, KIND `before`, `after`, `under`, `start` or `end`.
- `earwig-when` – A spoken date ("today", "tomorrow", "next week", "next month", "on Friday"); its value is what was said, which `earwig-spoken-time` makes a time, as "schedule" does. They're in `earwig-org.el`, as `earwig-spoken-time` uses Org's date reading.

Helpers:

- `earwig-with-input` calls a command with text typed into its first prompt.
- `earwig-downcase-first-word` undoes the capital Orukeet gives the first word.
- `earwig-parse-number` returns the number a spoken text says, in digits or words: "42", "forty-two", "one hundred and five", "a thousand", "1,000", "2 million". Numbers said one after another make one of all their digits, so "one one" is 11, "nineteen eighty-four" 1984 and "five twenty" 520, and a decimal after "point" or "decimal" ("two point five", "2.5") gives a float. Anything else signals an error that says what it couldn't read, `Can't parse number "five hundred hundred": "hundred" after "hundred"`. With a second argument, a decimal fails too ("Not a whole number"); with a third, it returns nil instead of failing.
- `earwig-raw-command` is the command as transcribed while it runs, with its punctuation, for passing on what was said.
- `earwig-part-range` returns `(BEG . END)` of an `earwig-part`, or of a part named in words, as in `(earwig-part-range "last two sentences")` or `(earwig-part-range "the section with budget")`; nil for the selection. It returns nil for anything else, such as words to look for, and signals a `user-error` if the part isn't there.
- `earwig-choose` shows a list to choose from, by voice or key, and calls back with what's chosen, see [Choosing from a list](#choosing-from-a-list).
- `earwig-defcommand` is how Earwig defines its own commands: a `phony-defun` that also takes `:help` for "what can I say", `:check`, a form that says whether the command can act on the buffer as it is, to choose between readings, and `:go t` for commands "go back" returns from.

### Examples

"git status" opens Magit; "good status" is how it's often heard:

```elisp
(with-eval-after-load 'earwig
  (phony-defun my/git-status ((| "magit" "magit status" (seq (| "git" "good") "status")))
    "Show Magit's status."
    (call-interactively #'magit-status)))
```

"open agenda" opens the agenda dispatcher. To go straight to a view of your own, here the one under the key "a", say "open my agenda", or take over Earwig's phrase with the same pattern, `("open" (? "the") "agenda")`:

```elisp
(with-eval-after-load 'earwig
  (phony-defun my/agenda ("open my agenda")
    "Open my agenda view."
    (org-agenda nil "a")))
```

"count words in last two paragraphs" shows how many words they have; the part can be named as the editing commands' targets are, as in "count words in this sentence" or "count words in the whole buffer", and plain "count words" counts the selection:

```elisp
(with-eval-after-load 'earwig
  (phony-defun my/count-words ("count words" (? "in" (part earwig-part)))
    "Count the words in PART, or the selection."
    (let ((range (earwig-part-range part)))
      (message "%d words" (count-words (car range) (cdr range))))))
```

"remind me tomorrow to call the bank" adds a TODO to inbox.org, scheduled for tomorrow; "remind me to …" leaves it unscheduled:

```elisp
(with-eval-after-load 'earwig
  (phony-defun my/remind ("remind me" (? (date earwig-when)) "to" (task earwig-text))
    "Add a TODO to the inbox, scheduled DATE."
    (let* ((time (earwig-spoken-time date))
           (org-capture-templates
            `(("v" "Voice reminder" entry
               (file ,(expand-file-name "inbox.org" org-directory))
               ;; TASK goes in as %i, so %-sequences in it aren't expanded
               ,(concat "* TODO %i"
                        (when time (format-time-string "\nSCHEDULED: <%Y-%m-%d %a>" time)))
               :immediate-finish t))))
      (org-capture-string (concat (upcase (substring task 0 1)) (substring task 1)) "v"))))
```

### Commands from earwig-contrib

[earwig-contrib](https://github.com/thndrbrrr/earwig-contrib) has more commands, written by Earwig's users as phony.el rules like the ones above: timers and reminders, Org capture to a GTD inbox, Denote notes, web searches, cleanup of dictated text by an LLM, and on macOS Spotify and screenshots, among others. They aren't part of Earwig: each file is a group of commands you load if you want it. Its README lists them, and how to install them and contribute your own.

## Customization reference

All options live under `M-x customize-group RET earwig RET`, the speech server, streaming and hold timing in subgroups.

- **`earwig-input-device`** – The microphone to record from (`"default"`: the one chosen in the system's sound settings), named as the recorder names it: Pincer as `earwig-pincer --list-devices` does, sox as its audio driver does.
- **`earwig-recorder`** – `auto` (Pincer when the program of `earwig-pincer-command` is found and it isn't stopped, sox otherwise), `pincer` or `sox`, for dictation and commands.
- **`earwig-recording-timeout`** – Seconds after which a recording that isn't streamed, a command or dictation without streaming, stops by itself (300; nil for no limit).
- **`earwig-audio-driver`**, **`earwig-pulse-latency`** – The driver sox records through (`auto`: coreaudio on macOS; pulseaudio, or alsa without a sound server, on Linux), and with PulseAudio, how much audio it hands sox at a time.
- **`earwig-toggle-keys`**, **`earwig-correct-keys`** – The keys of `earwig-mode` that toggle recording when tapped, and those that correct.
- **`earwig-push-to-talk`**, **`earwig-push-to-talk-keys`** – Whether there's push-to-talk (off by default), and the keys that record while held (the space bar).
- **`earwig-wake-word-commands`**, **`earwig-wake-words`** – Whether you can give commands while dictating by saying the wake word first (on by default), and the wake words ("zelda"), those of Pincer's model.
- **`earwig-wake-word-commands-end-at-pause`** – Whether a command after the wake word while dictating runs at `earwig-command-pause` once complete, as heard (on), or ends as dictation and is transcribed again.
- **`earwig-listen-mode`** – Hands-free mode: commands, and starting and ending dictation, after a wake word, without a key. Needs Pincer.
- **`earwig-pincer-command`** – How to start Pincer (`("earwig-pincer")`, on `exec-path`), which records what the keys start, with `earwig-recorder` `auto`, and listens in hands-free mode.
- **`earwig-pincer-model`**, **`earwig-pincer-threshold`** – Pincer's wake-word model (`"zelda"`), and the score at which it hears the wake word (nil: the model's own, 0.025 for zelda). See [Hands-free mode](#hands-free-mode).
- **`earwig-pincer-pre-roll`**, **`earwig-pincer-key-pre-roll`** – How far back Pincer's recording of a command after the wake word starts (1.5 s before it was heard), and of a recording started with a key (0.25 s).
- **`earwig-wake-word-keeps-provisional-text`**, **`earwig-repeated-wake-word`** – In hands-free mode, while you dictate with Pincer recording: whether the dictation the wake word interrupts goes in as its provisional text showed it (on), and what saying the wake word again during a command does (`next-command`, or `start-over`).
- **`earwig-chain-words`** – Words that can go between commands (`"and then"`). Commands are found without them too; with them, words that can't be checked, as "search" takes, end there. See [Several commands in a row](#several-commands-in-a-row).
- **`earwig-cancel-words`** – Words that, said last, cancel a command (`"cancel"`, `"never mind"`).
- **`earwig-message-command-words`** – How many words of a command that doesn't run "No voice command for …" and "Voice command dropped" show (8; nil for all), so dictation taken for a command doesn't end up in *Messages*.
- **`earwig-command-pause`**, **`earwig-unfinished-command-pause`** – Seconds of silence after a complete voice command before it runs, however it was started (1.5), and that end one that isn't complete yet (3; nil to wait for the key).
- **`earwig-command-key-stops-at-pause`** – Whether a command started with a tap of a command key stops at the pause after it (on; nil: only the key stops it).
- **`earwig-dictation-pause`** – Seconds of silence that end a stretch of dictation (1.5).
- **`earwig-dictation-silence-timeout`** – Seconds without speech after which dictation stops by itself (120; nil to stop it only with its key or by voice). As long as you keep talking, it goes on; not while a push-to-talk key is held.
- **`earwig-command-preview`**, **`earwig-provisional-command-display`** – Whether a command said with a command key shows in the echo area as you say it (on), and whether a command given while dictating shows in the echo area (the default) or the buffer.
- **`earwig-flash`**, **`earwig-flash-duration`** – Whether the text a command put in, moved, wrapped or changed flashes, so you see where it went or what changed (on), and for how long (1.5 s): a word capitalized or upper-cased, text formatted, each replacement, sentences joined, an Org heading marked done or its schedule. "where is TARGET" flashes either way.
- **`earwig-dash`** – The dash "wrap TARGET in dashes" puts on either side, with its spaces (`" — "`).
- **`earwig-corrections`**, **`earwig-corrections-commands`**, **`earwig-corrections-learned`** – "Wrong => right" corrections: for every transcription, for commands only, and those made with Cmd-e.
- **`earwig-filler-words`**, **`earwig-keep-capitalized`** – Words dropped from dictation, and words that keep their capital mid-sentence.
- **`earwig-format-dictation`**, **`earwig-spoken-format`**, **`earwig-literal-word`** – Spoken punctuation in dictation.
- **`earwig-log`** – Log what Earwig hears and does to *earwig-log* (off by default): transcriptions, commands, segments, the wake word and Pincer's events, each with the time. See [The log](#the-log).
- **`earwig-curly-quotes`** – Whether dictated quotes and apostrophes are curly: where `electric-quote-mode` is on (the default), everywhere, or nowhere.
- **`earwig-dictation-structure`** – Headings and list items said in dictation.
- **`earwig-format-markup`** – The markup "format STYLE" uses in each major mode.
- **`earwig-vad-min-score`**, **`earwig-vad-margin`** – With Pincer's VAD: the least mean score of speech that counts (0.5), and the audio kept before and after the speech sent to the server (0.3 s). See [Telling speech from noise](#telling-speech-from-noise).
- **`earwig-streaming`** and **`earwig-stream-*`** – Streaming (on by default): how loud and how long a sound must be to count as speech, with sox (`-speech-ratio`, `-speech-onset`, `-noise-floor`), provisional text and how much of the server's time it may take (`-provisional`, `-provisional-interval`, `-provisional-share`), the longest segment (`-max-segment`), and typing over provisional text (`-flush-on-key`, `-flush-punctuation`).
- **`earwig-hold-*`** – Telling a held key, push-to-talk, from a tap; `earwig-hold-debug` logs the key repeat intervals.
- **Faces and icons** – `earwig-mode-line-recording` (red), `earwig-mode-line-command` (blue) and `earwig-mode-line-transcribing` for REC, CMD and STT in the mode line, `earwig-mode-line-listening` (grey) for MIC in hands-free mode, and their icons ●, ▶ and ▷ (`earwig-recording-icon`, `earwig-command-icon`, `earwig-listening-icon`), also before provisional text (`earwig-provisional-icons`), with `earwig-provisional-chain-mark` between chained commands; `earwig-provisional` for provisional text, `earwig-provisional-command` for that of a command said while dictating (unset, it takes the color of CMD), and `earwig-flash` for text that flashes.
- **`earwig-speech-server-base-url`**, **`earwig-speech-server-model`** – The address of the speech server Earwig sends recordings to, and the model name it asks for.
- **`earwig-speech-server-command`**, **`earwig-speech-server-directory`** – How `M-x earwig-speech-server-start` runs the speech server as a subprocess of Emacs, and in which directory; unset, you start the server outside Emacs.
- **`earwig-speech-server-stop-timeout`** – Seconds `M-x earwig-speech-server-stop` waits for the server to shut down before killing it.
- **`earwig-check-app-id`** – The macOS bundle identifier of Emacs, whose press-and-hold setting `earwig-check-setup` reads.

Commands of your own aren't an option: they're `phony-defun` forms, see [Commands of your own](#commands-of-your-own). `earwig-extra-commands`, where they used to be, is no longer used.

## Troubleshooting

Run `M-x earwig-check-setup` first. Beyond what it finds:

| Symptom                                                              | Likely cause, and what to do                                                                                                                                                                                                       |
|----------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Recording shows, but no text ever comes                              | The server isn't running: `M-x earwig-speech-server-start`; `M-x earwig-speech-server-log` shows its output                                                                                                                        |
| The first words are cut off                                          | sox takes a moment to open the microphone: wait a beat after the key, or record with Pincer, which keeps it open and records from just before the key                                                                            |
| Holding the space bar only types spaces                              | `earwig-push-to-talk` is off, or the key doesn't repeat (press and hold, see [Microphone and keyboard timing](#microphone-and-keyboard-timing)), or repeats more slowly than `earwig-hold-*` expect: set `(setq earwig-hold-debug t)` to log the intervals to *Messages* |
| A spoken quote, punctuation or command is ignored or comes out wrong | Orukeet may have misheard it, or put punctuation in it: turn on `earwig-log` to see what it wrote, and add a correction for a mishearing that recurs                                              |
| Dictation stops while the key is still held                          | Repeats arrive further apart than `earwig-hold-release-delay`                                                                                                                                                                      |
| A sentence is split at a pause to think                              | Raise `earwig-dictation-pause`                                                                                                                                                                                                     |
| Streaming never ends a segment                                       | Background noise counts as speech: record with Pincer, whose VAD tells speech from noise; with sox, raise `earwig-stream-speech-ratio`, or `earwig-stream-noise-floor` for a microphone with noise suppression                      |
| Streaming cuts in the middle of quiet speech                         | With sox, lower `earwig-stream-speech-ratio`; with Pincer, lower `earwig-vad-min-score`, or Pincer's `--vad-threshold`                                                                                                             |
| The first syllable of a short word is lost                           | Lower `earwig-stream-speech-onset`                                                                                                                                                                                                 |
| The fan runs while you dictate                                       | Each transcription keeps the CPU busy: raise `earwig-stream-provisional-interval`, lower `earwig-stream-provisional-share`, or turn off `earwig-stream-provisional`                                                                 |
| The same word keeps coming out wrong                                 | Fix it once with Cmd-e; it's remembered in `earwig-corrections-learned`                                                                                                                                                            |
| A voice command does nothing                                         | It runs once you stop it: pause, or tap Cmd-f again. With `earwig-command-key-stops-at-pause` nil, only the key stops it                                                                                                           |
| A command runs before you've finished                                | A pause of `earwig-command-pause` after a complete command ends it: say it without pausing, or raise the option. Commands that take any words, like "select WORDS", are complete after the first word                           |
| The wake word, or something that sounds like it, ends up in the dictation | Orukeet heard it as words that don't sound like it, so Earwig can't tell it from dictation: the `split` lines of `earwig-log` show how, and add that to `earwig-wake-words` if it's not a phrase you'd dictate |
| A command isn't recognized                                           | "what can I say"; all of what you say has to read as commands, so a word too many makes it fail. `earwig-log` shows how it was heard and read                                                                         |
| Two commands run where you meant one, or the other way round         | Pause between them, or say "and then"; see [Several commands in a row](#several-commands-in-a-row)                                                                                                                                 |
| A target picks the wrong place                                       | Name it more closely: "the next budget", "budget in this paragraph", "the second sentence with budget"; "where is TARGET" shows what it finds                                                                                     |
| Pincer won't start, or the wake word does nothing                    | *Messages* shows the command Pincer was started with ("Starting Pincer: …"): try it in a terminal. `M-x earwig-pincer-log` shows what it wrote to stderr; `earwig-log` logs its events, and why a wake word was ignored. With `earwig-recorder` `auto`, sox records until `M-x earwig-pincer-start` |
| "no handler for given file type `pulseaudio'"                        | sox lacks the driver: on Debian and Ubuntu install `libsox-fmt-pulse` (or `libsox-fmt-alsa`), or set `earwig-audio-driver` to one sox has                                                                                        |
| `earwig-extra-commands` is no longer used                            | Commands of your own are `phony-defun` forms now: see [Commands of your own](#commands-of-your-own)                                                                                                                                |

## Source files

- `earwig.el`: `earwig-mode`, recording, what happens to a transcription
- `earwig-server.el`: sending recordings to the speech server, and starting and stopping it
- `earwig-platform.el`: what differs from one operating system to another
- `earwig-cleanup.el`: fillers, corrections, spoken punctuation, fitting text in
- `earwig-log.el`: the log of what Earwig hears and does, `earwig-log`
- `earwig-grammar.el`: voice commands as a phony.el grammar: finding them in what's said and choosing between readings
- `earwig-phony.el`: what Earwig needs from phony.el that its public API doesn't have yet
- `earwig-commands.el`, `earwig-edit.el`: spoken commands; `earwig-edit.el` also has the targets
- `earwig-move.el`: moving, copying and wrapping text, making room for new headings and items, links, focus
- `earwig-structure.el`: headings and lists, as commands and in dictation, and joining sentences
- `earwig-org.el`: Org TODOs, scheduling and the agenda, as commands
- `earwig-choose.el`: choosing from a list, by voice or key, `earwig-choose`
- `earwig-fix.el`: "fix command", learning what a misheard command meant
- `earwig-stream.el`: streaming dictation and provisional text
- `earwig-hold.el`: tap versus hold, and push-to-talk
- `earwig-check.el`: `M-x earwig-check-setup`
- `earwig-tutorial.el`: `M-x earwig-tutorial`, which opens `docs/tutorial.md`, in a frame of its own, beside fresh copies of the practice files in `docs/tutorial/`
- `earwig-pincer.el`: recording through Pincer, and hands-free mode, commands after the wake word Pincer listens for
- `docs/roadmap/`: what's planned
- `test/earwig-test.el`: the tests
