# Earwig

[![License: GPL v3](https://img.shields.io/badge/License-GPL_v3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)

Earwig is a dictation and voice commands package for Emacs, inspired by [Sacha Chua's speech recognition setup](https://sachachua.com/blog/category/speech-recognition/).

Earwig supports push-to-talk, streaming transcription that shows words as you say them, a grammar of editing commands, and corrections it learns. Speech is transcribed locally by [Orukeet](https://github.com/Oruk-AI/orukeet).

Say the wake word, "Zelda", and a command, or "Zelda, continue" to dictate, without touching a key. Or tap a key to talk and tap it again to stop, or use push-to-talk and hold the space bar down while you talk. Dictation is cleaned up and fitted to where it goes, and spoken commands edit text by a verb and a target: "select last two words", "replace Monday with Tuesday in this paragraph", "move the item with eggs under the heading with shopping".

Earwig is made for writing structured text: notes, plans, drafts and documents, in Org and Markdown above all, where you dictate headings, lists and paragraphs, and edit by word, sentence, paragraph, item and section. It isn't made for writing code. Its targets are words and sentences, not expressions or identifiers, and while you can dictate into a code buffer, nothing there knows the code's syntax.

Earwig runs on macOS and Linux.

This README covers installing, setting up and using Earwig. The [tutorial](docs/tutorial.md) teaches it step by step, with exercises, and the [manual](docs/manual.md) has the full reference.

> [!NOTE]
> [Claude](https://claude.ai) wrote most of it, while I spent decades in software engineering learning what to make, what to keep, and what to throw away. ¯\\_(ツ)\_/¯

## Demo

v0.4.0, showing wake words and custom commands:

https://github.com/user-attachments/assets/b0fcecfa-5b90-4fbc-a579-ea92fd0fa68e

v0.2.0:

https://github.com/user-attachments/assets/c98e9aa4-047d-4ef0-beb1-6defd6b9202d

## What's new in 0.4.0

Earwig is hands-free now: say "Zelda" and a command, or "Zelda, dictation" or "Zelda, continue" to dictate, without touching a key, and give a command in the middle of dictation without pausing first. [Pincer](https://github.com/thndrbrrr/earwig-pincer), a helper program, listens for the wake word and records: the microphone stays open, so no word is cut at the start, and its voice activity detector tells your voice from music or a fan.

Also new:

- **Linux:** Earwig runs on Linux now, as well as macOS, recording with Pincer or sox. The keys are F7, F8 and F9 there, in place of Cmd-d, Cmd-f and Cmd-e.
- **A tutorial:** `M-x earwig-tutorial` teaches Earwig step by step, from your first dictated sentence to restructuring an outline without leaving dictation, in a frame of its own with buffers to practise on. The guide is also [here](docs/tutorial.md).
- **New voice commands:** "continue" and "stop dictation"; "check", "uncheck" and "toggle" check off checkboxes ("check this item", "uncheck every checkbox in this section"); "go to PART" goes to its start ("go to the next heading"); "deselect" (or "clear selection") deactivates the region; "revert buffer" (or "reload") reverts the buffer from its file; and "fix command" teaches Earwig a misheard command.
- **New ways to target text:** "here" is the word the cursor is in ("delete from here to however"); "back to TARGET", "from TARGET" and "until TARGET" go from the cursor back or on to it ("rewrite back to middle", "delete until the end of the paragraph"); "the rest of PART" goes to its end ("rewrite the rest of the sentence"); "this list" is the list the cursor is in; and "next one" and "previous one" step on by heading, item or whatever you went to last.
- **Choosing from a list by voice**, and checking several items in it.
- **Commands while dictating** that run as soon as they're complete, dictation that stops by itself after a long silence, and a log of what Earwig hears and does (`earwig-log`).

If you're upgrading:

- The wake word is "Zelda" instead of "okay", also for commands while dictating. With the keys only, `(setopt earwig-wake-words '("okay" "ok"))` keeps "okay"; hands-free mode needs the word of Pincer's model.
- Set up Pincer ([Setup](#setup), step 2) for hands-free mode, and turn it on with `(earwig-listen-mode 1)`. Without Pincer, Earwig records with sox, as before; ffmpeg no longer records.
- The pause settings are renamed, `earwig-log` replaces the two log options, and "add to TARGET" now dictates. The [changelog](CHANGELOG.md) has the details.

## Features

- **Dictation** into any buffer, cleaned up as it goes in: filler words like "uhm" dropped, spoken punctuation turned into symbols, capitals and spacing fitted to where the text goes.
- **Structure as you talk:** in Org and Markdown, "new heading" and "new item" start a heading or list item mid-dictation.
- **Streaming:** words appear while you talk and settle at each pause.
- **Hands-free:** say "Zelda" and a command, or "Zelda, continue" to dictate, without touching a key. [Pincer](https://github.com/thndrbrrr/earwig-pincer), a helper program, listens for the wake word on your computer.
- **Tap or hold:** tap a key to start and stop, or hold the space bar to talk.
- **No word cut, and no noise taken for speech:** a recording starts the moment you say the wake word or press a key. The voice activity detector tells your voice from music or a fan.
- **Voice commands** to select, delete, move, copy, swap, wrap, format and replace text by a verb and a target, to add headings and list items, and to get around Emacs.
- **Easy targeting and navigating:** "the first word of every item in the section with risks", "the second through fourth items", "the paragraph with budget".
- **Commands one after another**, with or without "and then": "select last sentence format bold".
- **Commands while dictating:** say "Zelda" and one or more commands, and carry on dictating.
- **Corrections** that Earwig learns, so a word misheard once is right from then on.
- **Commands of your own**, as [phony.el](https://github.com/ErikPrantare/phony.el) grammar rules, and more from other users in [earwig-contrib](https://github.com/thndrbrrr/earwig-contrib): timers and reminders, Org capture, Denote, web searches, Spotify and more.
- **Local transcription** by [Orukeet](https://github.com/Oruk-AI/orukeet).

## Requirements

- macOS or Linux
- Emacs 29.1 or newer
- [phony.el](https://github.com/ErikPrantare/phony.el) 4.0.0, from MELPA (installed with Earwig when MELPA is in `package-archives`). Earwig currently uses some of its internals, so a later version may need a later Earwig
- curl, git, and [uv](https://docs.astral.sh/uv/) to install Pincer and Orukeet
- A recorder: [Pincer](https://github.com/thndrbrrr/earwig-pincer) (recommended; on Linux it needs PortAudio), which hands-free mode needs too; or sox, on Linux with its pulseaudio or alsa driver
- [Orukeet](https://github.com/Oruk-AI/orukeet) with its speech server (Python 3.12, which uv brings if the system has another)

## Installation

Install Earwig from its repository, with `use-package` (Emacs 30) or `M-x package-vc-install`. Earwig also needs to know where Pincer and the speech server are: the settings below assume Pincer is installed in `~/.local/share/earwig-pincer`, and the server in `~/.local/share/orukeet`, listening on port 18178, as set up in steps 2 and 3 of [Setup](#setup).

```elisp
(use-package earwig
  :vc (:url "https://github.com/thndrbrrr/earwig" :rev :newest)
  :custom
  (earwig-pincer-command '("~/.local/share/earwig-pincer/.venv/bin/earwig-pincer"))
  (earwig-speech-server-directory "~/.local/share/orukeet")
  (earwig-speech-server-command '(".venv/bin/python" "local_server.py"
                                  "--installation" "installation.json"
                                  "--port" "18178"))
  (earwig-speech-server-base-url "http://127.0.0.1:18178")
  :config
  ;; Hands-free mode, which turns earwig-mode on; (earwig-mode 1) for the keys only
  (earwig-listen-mode 1))
```

`:rev :newest` installs the latest commit; without it, `use-package` installs the last release, the commit that last changed the version number. `M-x package-vc-install` installs the latest commit too; set the options with `setopt` as below.

Alternatively, clone the repository, add its directory to your `load-path`, and turn Earwig on:

```elisp
(add-to-list 'load-path "/path/to/earwig")
(require 'earwig)
(setopt earwig-pincer-command '("~/.local/share/earwig-pincer/.venv/bin/earwig-pincer")
        earwig-speech-server-directory "~/.local/share/orukeet"
        earwig-speech-server-command '(".venv/bin/python" "local_server.py"
                                       "--installation" "installation.json"
                                       "--port" "18178")
        earwig-speech-server-base-url "http://127.0.0.1:18178")
;; Hands-free mode, which turns earwig-mode on; (earwig-mode 1) for the keys only
(earwig-listen-mode 1)
```

## Setup

1. **Tools.** Install uv, and what the recorders need:

   ```sh
   # macOS
   brew install uv
   brew install sox                                        # only to record with sox

   # Debian, Ubuntu
   curl -LsSf https://astral.sh/uv/install.sh | sh
   sudo apt install curl git libportaudio2                 # libportaudio2 for Pincer
   sudo apt install sox libsox-fmt-pulse libsox-fmt-alsa   # only to record with sox

   # Fedora
   curl -LsSf https://astral.sh/uv/install.sh | sh
   sudo dnf install curl git portaudio                     # portaudio for Pincer
   sudo dnf install sox                                    # only to record with sox
   ```

2. **Pincer.** Install [Pincer](https://github.com/thndrbrrr/earwig-pincer), the helper that records and listens for the wake word, in the directory the configuration under [Installation](#installation) names, and download its models:

   ```sh
   git clone https://github.com/thndrbrrr/earwig-pincer ~/.local/share/earwig-pincer
   cd ~/.local/share/earwig-pincer
   uv sync
   uv run earwig-pincer --download-models  # the wake word's model, and the voice activity detector's
   ```

   `earwig-recorder` is `auto`: Earwig records with Pincer when it finds the program of `earwig-pincer-command`, and with sox otherwise, so to record with sox, skip this step. Pincer runs while `earwig-mode` is on, so the microphone stays open (the orange dot on macOS); `M-x earwig-pincer-stop` closes it, and Earwig records with sox until `M-x earwig-pincer-start`. Without Pincer there's no hands-free mode: use the keys, and `(earwig-mode 1)` in place of `(earwig-listen-mode 1)` in the configuration. To always record with sox and keep Pincer for hands-free mode, `(setopt earwig-recorder 'sox)`. See [Recording through Pincer](docs/manual.md#recording-through-pincer).

3. **Speech server.** Install Orukeet and its example server, `local_server.py`, in a directory of their own, the one the configuration under [Installation](#installation) names (see Orukeet's [local server guide](https://github.com/Oruk-AI/orukeet/blob/main/examples/local-server.md)):

   ```sh
   mkdir -p ~/.local/share/orukeet && cd ~/.local/share/orukeet

   # Orukeet itself, on Python 3.12
   uv venv --python 3.12 --seed .venv
   .venv/bin/pip install https://github.com/Oruk-AI/orukeet/releases/download/v0.1.1/orukeet-0.1.1-py3-none-any.whl
   .venv/bin/orukeet install --device cpu --cache ./orukeet-cache --output installation.json

   # The server, from Orukeet's examples/
   curl -fLO https://raw.githubusercontent.com/Oruk-AI/orukeet/main/examples/local_server.py
   curl -fLO https://raw.githubusercontent.com/Oruk-AI/orukeet/main/examples/local-server-requirements.txt
   .venv/bin/pip install -r local-server-requirements.txt
   ```

   The runtime and model take about 700 MB. With the configuration from [Installation](#installation), Earwig starts the server for you, in the background, as `earwig-mode` is turned on; with `earwig-speech-server-autostart` nil, dictating while no server answers offers to start it instead. Or use `M-x earwig-speech-server-start` (`-stop`, `-toggle`, `-log`). The server's default port, 8000, is a common one, so the configuration starts it on port 18178 instead. To run it yourself, or to use another server, see [The speech server](docs/manual.md#the-speech-server) in the manual.

4. **Keyboard and microphone.** Push-to-talk tells a held key from a tap by the key repeating; a fast key repeat makes it notice a hold and its release sooner (see [Microphone and keyboard timing](docs/manual.md#microphone-and-keyboard-timing)).

   On **macOS**:
   - Holding a key must repeat it rather than show the accent menu (restart Emacs afterwards):

     ```sh
     defaults write org.gnu.Emacs ApplePressAndHoldEnabled -bool false
     ```

   - Key repeat is in System Settings › Keyboard.
   - macOS asks for microphone access the first time Emacs records; if it was denied, allow Emacs under System Settings › Privacy & Security › Microphone.

   On **Linux**:
   - Key repeat is in the desktop's keyboard settings. On GNOME, or under X11:

     ```sh
     gsettings set org.gnome.desktop.peripherals.keyboard delay 250
     gsettings set org.gnome.desktop.peripherals.keyboard repeat-interval 30
     xset r rate 250 33                           # X11: 250 ms, then 33 a second
     ```

   - Earwig records from the sound server's default input, PulseAudio's or PipeWire's. If it records only silence, check the input isn't muted or turned down, e.g. with pavucontrol. An Emacs from Flatpak or Snap may not be able to run Pincer or sox.

5. **Check.** Run `M-x earwig-check-setup` until everything is ✓. It records half a second from the microphone, sends it to the server, and checks the keyboard settings. Orukeet takes up to about 20 seconds to load after it starts.

## Usage

New to Earwig? `M-x earwig-tutorial` takes you through it step by step, from your first dictated sentence to editing an outline without leaving dictation, with practice files to try each command on. You can also read [the tutorial](docs/tutorial.md) on its own.

### Hands-free

With hands-free mode on (`earwig-listen-mode`), as the configuration above has it, say "Zelda" and a command, and it runs when you pause: "Zelda, go to top". "Zelda, continue" starts dictation where you are, and "Zelda, stop dictation" ends it. While you dictate, "Zelda" and a command, at any moment, gives the command, and you carry on dictating. The microphone stays open while Earwig is on; `M-x earwig-pincer-stop` closes it until `M-x earwig-pincer-start`. See [Hands-free mode](docs/manual.md#hands-free-mode) in the manual.

### Keys

| macOS                       | Linux             | Tap                                                                | Hold                     |
|-----------------------------|-------------------|--------------------------------------------------------------------|--------------------------|
| Cmd-d, keypad 0             | F7, keypad 0      | start dictation; tap again to stop                                 |                          |
| Cmd-f, keypad Enter         | F8, keypad Enter  | start a voice command; it runs at a pause, or tap again           |                          |
| Cmd-e, keypad `.`           | F9, keypad `.`    | correct the word before point (or the region) and remember the fix |                          |
| Space, with push-to-talk on | the same          | types a space                                                      | dictate until you let go |
| C-g, while recording        | the same          | cancel a command, or dictation that doesn't stream                 |                          |

On Linux the desktop keeps the Super key, Emacs's name for Cmd, for itself, so the function keys take its place; where Cmd-d, Cmd-f and Cmd-e come up below, read F7, F8 and F9. Without the keys, `M-x earwig-dictate` and `M-x earwig-command` start and stop recording too.

Push-to-talk is off until you turn it on with `(setopt earwig-push-to-talk t)`. To use other keys, see [Configuration](#configuration).

### Ways of working

| Mode                    | How                                                                   | For                                         |
|-------------------------|-----------------------------------------------------------------------|---------------------------------------------|
| Hands-free (needs Pincer) | Say "Zelda" and a command: "Zelda, continue this sentence"          | Working without the keyboard                |
| Command while dictating | Say "Zelda" and the command, pause, carry on (with the keys only, pause before "Zelda" too) | Editing without leaving dictation |
| Dictation               | Tap Cmd-d, talk, tap Cmd-d again                                      | Writing                                     |
| Push-to-talk            | Hold the space bar while you talk                                     | Short bursts of writing                     |
| Voice command           | Tap Cmd-f, say the command, pause (or tap Cmd-f again)                | Editing, moving around, running commands    |
| Correction              | Put point after a misheard word and press Cmd-e                       | Fixing a mishearing for good                |

- **Text appears as you talk**, grey until a pause, then final. A command said after "Zelda" shows in blue and runs at the pause after it, once it's complete.
- **Dictation follows point:** click somewhere else, or say "Zelda, go before moonbase", and what you say next goes there.
- **A voice command runs when you pause.** Recording stops after 1.5 seconds of silence once what you said is a complete command (`earwig-command-pause`), or after 3 seconds if it isn't one yet (`earwig-unfinished-command-pause`). Tap Cmd-f again to run it sooner. To stop commands only with the key, set `(setopt earwig-command-key-stops-at-pause nil)`.
- **Several commands in a row:** "select last sentence format bold", or with "and then" between them. End with "never mind" or "cancel" and nothing runs.
- **Undo:** each command, and each stretch of dictation, is one undo step. "scratch that" takes back what you said since the last pause, "undo" the whole stretch since the last command; "undo" again goes further back, rather than redoing.

The manual has the details: [how a command is recognized](docs/manual.md#how-a-command-is-recognized), [commands while dictating](docs/manual.md#commands-while-dictating), and [streaming](docs/manual.md#streaming-and-provisional-text).

### Commands

Editing commands combine a verb with a target: "select last two words", "delete that", "capitalize deadline", "cut because through Friday". A target is built the way you'd say it: a unit (word, sentence, paragraph, line, heading, section, item, checkbox, link), with a quantity before it ("last two", "the third", "every") and a filter after it ("with budget", "without a date", "ending with Friday"), and parts nested in each other with "in" or "of", as deep as you like.

Take this Org buffer, with the cursor at the end of the last line:

```org
* Launch plan
** Risks
- Venue may fall through
- Catering is late
- Speakers cancel
- Budget overruns
** Open questions
- Who hosts?
** Timeline
The venue opens at nine. Doors close at noon. Everyone leaves by five.
```

| Say                                                                  | Gives                                                                    |
|----------------------------------------------------------------------|--------------------------------------------------------------------------|
| delete the second sentence                                           | The venue opens at nine. Everyone leaves by five.                        |
| select last sentence format bold                                     | The venue opens at nine. Doors close at noon. *Everyone leaves by five.* |
| move last sentence to the start of this paragraph                    | Everyone leaves by five. The venue opens at nine. Doors close at noon.   |
| uppercase the second sentence through the end of this paragraph      | The venue opens at nine. DOORS CLOSE AT NOON. EVERYONE LEAVES BY FIVE.   |
| delete the last two items of the section with risks                  | Risks keeps "Venue may fall through" and "Catering is late"              |
| duplicate the item with catering and then replace catering with parking in that | "Parking is late" under "Catering is late"                    |
| swap the section with timeline with the section with risks           | the two sections trade places, with everything under them                |

You never had to go to the risks to work on them. And you don't have to stop dictating for any of it. Say "Zelda" and the commands, pause, and carry on:

> …so that's where we stand. Zelda, move the second through fourth items of the section with risks under the heading with open questions and then format bold the first word of every item in that. *(pause)* Next, the budget…

```org
** Risks
- Venue may fall through
** Open questions
- Who hosts?
- *Catering* is late
- *Speakers* cancel
- *Budget* overruns
```

Three items picked by position in a section picked by its words, moved under another heading, and marked up through "that", which is always what the last command put in. Then "Next, the budget…" goes on at the end of the timeline, where you were.

Say "what can I say" for the full list:

| Kind                                                                                            | Say                                                                                                                                                                                          |
|-------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [Edit](docs/manual.md#editing-a-verb-and-a-target)                                              | select, delete, cut, copy, capitalize, uppercase, lowercase, title case + TARGET                                                                                                             |
| [Targets](docs/manual.md#editing-a-verb-and-a-target)                                           | that · [QUANTITY] UNIT [FILTER] · PART in / of PART · WORDS · every WORDS · WORDS in PART · A and B · A through B · TARGET through TARGET · the end of TARGET · the parent heading |
| [Units, quantities, filters](docs/manual.md#units-quantities-and-filters)                       | word, sentence, paragraph, line, heading, section, item, checkbox, link · this, next, last [N], first [N], the third, second to last, the third through fifth, every · with, without, starting with, ending with WORDS |
| [Format](docs/manual.md#formatting) (Org, Markdown)                                             | format bold, italic, underline, code, verbatim, strike through, plain + TARGET                                                                                                               |
| [Replace](docs/manual.md#replacing)                                                             | replace A with B · replace A with B in TARGET · replace A with B everywhere · replace the next / every A with B · replace TARGET with B |
| [Move](docs/manual.md#moving-and-other-editing)                                                 | go before TARGET · go after TARGET · go to PART · go to the end of TARGET · next one · go to top · go to line N · go to heading NAME · go back |
| [Continue](docs/manual.md#continuing-somewhere-else)                                            | continue this sentence · continue last / next sentence · continue paragraph · continue after / before TARGET · continue at the start of TARGET · continue where I left off · add to TARGET, each then dictating |
| [Rearrange](docs/manual.md#moving-copying-and-wrapping)                                         | move TARGET after TARGET · copy TARGET under TARGET · swap A with B · duplicate · rewrite · wrap TARGET in quotes · unwrap · replace the commas around TARGET with dashes |
| [Clipboard and undo](docs/manual.md#moving-and-other-editing)                                   | paste · deselect · scratch that · undo · redo · revert buffer                                                                                                                                |
| [Headings and lists](docs/manual.md#headings-and-lists-org-and-markdown) (Org, Markdown)        | new heading · new subheading · new item · new sub item · new checkbox, each with optional TEXT · check · uncheck · toggle TARGET                                                            |
| [Headings and lists](docs/manual.md#headings-and-lists-org-and-markdown)                        | new heading after TARGET · new item under TARGET · new paragraph before TARGET · go into TARGET |
| [Sentences](docs/manual.md#joining-sentences)                                                   | join last sentence · join last sentence with comma                                                                                                                                           |
| [Emacs](docs/manual.md#emacs-and-org-commands)                                                  | save · search · switch to buffer NAME · other window · scroll down · close buffer · comment that · run command NAME                                                                          |
| [Emacs](docs/manual.md#emacs-and-org-commands)                                                  | focus on TARGET · show everything · where is TARGET · open the link with WORDS |
| [Org](docs/manual.md#emacs-and-org-commands)                                                    | mark done · toggle todo · schedule for tomorrow · open agenda                                                                                                                                |

### Dictation

Dictation drops "um" and "uh", applies your corrections, and fits the text to where it goes. Say punctuation and breaks where you want them:

| Say                                              | Gives                       |
|--------------------------------------------------|-----------------------------|
| comma, period, colon, semicolon                  | `,` `.` `:` `;`             |
| question mark, exclamation mark                  | `?` `!`                     |
| open quote, close quote, open paren, close paren | `"` `"` `(` `)`             |
| em dash, ellipsis                                | `—` `…`                     |
| new line, new paragraph                          | a line break, a blank line  |
| new sentence                                     | a capital for the next word |

Say "literal" before one of these to keep it as words: "a literal period of time". "new line", "new paragraph" and "new sentence" need a pause, or punctuation, before them: mid-sentence, "a new line" stays words. The manual lists [all spoken punctuation](docs/manual.md#spoken-punctuation), quotes and dialogue included.

**Structure.** In Org and Markdown, "new heading", "new subheading", "new item", "new sub item" and "new checkbox" at the start of a sentence start one, without the wake word, so you can dictate a whole outline in one go. "That's all for now. New heading. Next steps. First we plan it. New item, buy milk. New item, call mum." gives

```org
That's all for now.
** Next steps
First we plan it.
- Buy milk
- Call mum
```

**Fixing as you go.** Say "Zelda" and a command, and carry on:

| Say                                       | For                                                               |
|-------------------------------------------|-------------------------------------------------------------------|
| Zelda, scratch that                       | taking back what you just dictated                                |
| Zelda, delete last three words            | a false start                                                     |
| Zelda, join last sentence                 | a sentence a pause split in two                                   |
| Zelda, rewrite last sentence … Zelda, go back | saying a sentence again: it goes, you dictate its replacement, and "go back" returns to where you were |
| Zelda, go into the heading with budget … Zelda, go back | adding to another section, and coming back            |
| Zelda, stop dictation                     | ending dictation without a key; in [hands-free mode](docs/manual.md#hands-free-mode), "Zelda, continue" starts it again |
| Zelda, continue last sentence             | adding to the sentence before, before its period; "continue" anywhere starts dictation too |
| Zelda, new item under the item with eggs  | a sub-item somewhere else, dictated next                          |

A word that's misheard again and again: put the cursor after it, press Cmd-e and type the right one. Earwig remembers it from then on (see [corrections](docs/manual.md#corrections)). A command that's misheard ("No voice command for …"): say "fix command", choose what you meant ("choose 1"), and Earwig learns it, your own commands too (see [fixing a misheard command](docs/manual.md#fixing-a-misheard-command)).

## Configuration

All options are in `M-x customize-group RET earwig RET`. These are the ones most worth knowing:

| Option                                                           | Default                     | What it does                                                         |
|------------------------------------------------------------------|-----------------------------|----------------------------------------------------------------------|
| `earwig-speech-server-command`, `earwig-speech-server-directory` | nil                         | How and where Earwig starts the speech server; nil to start it yourself |
| `earwig-speech-server-autostart` | t | Start the speech server as `earwig-mode` is turned on; nil to be asked when recording instead |
| `earwig-speech-server-base-url`                                | `"http://127.0.0.1:18178"`  | Where the speech server listens                                      |
| `earwig-input-device`                                          | `"default"`                 | The microphone, as named in the system's sound settings              |
| `earwig-pincer-command`                                        | `("earwig-pincer")`         | How to start [Pincer](docs/manual.md#recording-through-pincer), which records, and listens in hands-free mode (`earwig-listen-mode`) |
| `earwig-recorder`                                              | `auto`                      | `pincer`, `sox`, or `auto`: Pincer when it's installed, sox otherwise |
| `earwig-toggle-keys`                                           | Cmd-d, keypad 0; Cmd-f, keypad Enter (F7, F8 on Linux) | Keys tapped to start and stop dictation or a command        |
| `earwig-push-to-talk`                                          | nil                         | Turns push-to-talk on                                                |
| `earwig-push-to-talk-keys`                                     | Space                       | Keys held down to talk                                               |
| `earwig-correct-keys`                                          | Cmd-e, keypad `.` (F9 on Linux) | Keys that correct a misheard word                                |
| `earwig-streaming`                                             | t                           | Show text while you talk                                             |
| `earwig-dictation-pause`                                       | 1.5                         | Seconds of silence that end a stretch of dictation                   |
| `earwig-listen-mode`                                           | off                         | Hands-free mode: commands after the wake word, without a key; needs Pincer |
| `earwig-wake-words`                                            | `("zelda")`                 | The wake words, as transcribed: those of Pincer's model              |
| `earwig-pincer-model`, `earwig-pincer-threshold`               | `"zelda"`, nil              | Pincer's wake-word model, and the score at which it hears it (nil: the model's own) |
| `earwig-wake-word-commands`                                    | t                           | Give commands while dictating by saying the wake word first                 |
| `earwig-command-pause`                                         | 1.5                         | Seconds of silence after a complete voice command before it runs     |
| `earwig-unfinished-command-pause`                              | 3                           | Seconds of silence that end a command that isn't complete yet        |
| `earwig-command-key-stops-at-pause`                            | t                           | A command started with a key stops at the pause after it; nil to stop it with its key |
| `earwig-provisional-command-display`                           | `buffer`                    | Show a command said while dictating in the buffer, or in the `echo-area` |
| `earwig-flash`                                                 | t                           | Flash the text a command put in, moved, wrapped or changed           |
| `earwig-dictation-structure`                                   | t                           | "new heading" and "new item" in dictation                            |
| `earwig-corrections`                                           | nil                         | Your own "wrong => right" corrections                                |
| `earwig-hold-*`                                                |                             | Push-to-talk timing, to fit your key repeat                          |
| `sentence-end-double-space`                                    | t (Emacs's)                 | Set it to nil unless you end sentences with two spaces: otherwise Earwig sees a paragraph of single-spaced sentences as one |

For example, to dictate by holding the space bar or Cmd-d, give commands by holding F6, and pick a microphone:

```elisp
(setopt earwig-push-to-talk      t
        earwig-push-to-talk-keys '(("SPC" . dictate) ("s-d" . dictate) ("<f6>" . command))
        earwig-input-device      "Display Audio"
        sentence-end-double-space nil)
```

The manual has [every option](docs/manual.md#customization-reference).

## Commands of your own

Voice commands, Earwig's and yours, are rules of a [phony.el](https://github.com/ErikPrantare/phony.el) grammar. Define yours with `phony-defun`: a name, a pattern of words, an optional docstring and the body that runs. They're found in what's said like Earwig's, and win over Earwig's for the same words.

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

Earwig has rules and helpers for commands like these, such as `earwig-number` for spoken numbers and `earwig-part` for targets like "this paragraph". The manual describes [all of them, with more examples](docs/manual.md#commands-of-your-own). Commands of your own used to be regexps in `earwig-extra-commands`, which is no longer used: rewrite them with `phony-defun`.

### Commands from earwig-contrib

[earwig-contrib](https://github.com/thndrbrrr/earwig-contrib) has commands that Earwig's users wrote, as phony.el rules, in files you load as you need them. Among them:

- **Timers and reminders:** "timer 3 minutes", "alarm half past five", "remind me in 20 minutes to call John".
- **Org capture** to a GTD inbox: "inbox call the dentist due Friday tagged phone", then tag, schedule, refile or discard it, and open the agenda.
- **Notes with Denote:** "new note about TITLE", "find note NAME".
- **Web:** "google QUERY", Gmail, and Google Calendar.
- **Emacs:** toggle margins, new buffer, eval the buffer or region, Magit status.
- **Dictation cleanup by an LLM:** "clean up last paragraph" rewrites dictated text in the background, with Claude Code or a program of your choice.
- **macOS:** scroll the frontmost app, lock the screen, control Spotify, and capture the browser's page, a clipping or a screenshot to the inbox.

## Troubleshooting

Run `M-x earwig-check-setup` first. Beyond what it finds:

| Symptom                                 | What to do                                                                                              |
|-----------------------------------------|---------------------------------------------------------------------------------------------------------|
| Recording shows, but no text ever comes | Start the server, `M-x earwig-speech-server-start`; `M-x earwig-speech-server-log` shows its output     |
| The first words are cut off             | sox takes a moment to open the microphone: wait a beat after the key, or record with Pincer (Setup, step 2) |
| "Pincer stopped, so Earwig records with sox …" | Pincer exited or couldn't start: the message ends with why, and `M-x earwig-pincer-log` has the rest. `M-x earwig-pincer-start` tries again |
| Holding the space bar only types spaces | Turn on `earwig-push-to-talk`; on macOS, turn off press and hold (Setup, step 4)                        |
| The same word keeps coming out wrong    | Fix it once with Cmd-e; Earwig remembers it                                                             |
| A voice command does nothing            | It runs once you stop it: pause, or tap Cmd-f again. With `earwig-command-key-stops-at-pause` nil, only the key stops it |
| A command runs before you've finished   | Say it without pausing, or raise `earwig-command-pause`; commands that take any words, like "select WORDS", are complete after the first word |
| A command isn't recognized              | Say "what can I say"; all of what you say has to read as commands                                       |
| "this sentence" is the whole paragraph  | `(setopt sentence-end-double-space nil)`, unless you end sentences with two spaces                      |

The manual has [more](docs/manual.md#troubleshooting), on streaming and push-to-talk timing among others.

## Development

Run the tests from the repository, with phony.el installed. `earwig-test-stream` and `earwig-test-record-runs-whole` send speech made by macOS's `say` through the server, and are skipped unless both are there. `earwig-test-paste-evil` is skipped unless evil is on the load path (add `-L path/to/evil`). The tests through [Pincer](https://github.com/thndrbrrr/earwig-pincer) are skipped unless `earwig-pincer` is on the path, or the environment variable `EARWIG_PINCER` names it.

```sh
emacs -Q --batch -L . \
  --eval '(progn (package-initialize) (require (quote phony)))' \
  -l test/earwig-test.el -f ert-run-tests-batch-and-exit
```

The manual lists the [source files](docs/manual.md#source-files), and [docs/roadmap](docs/roadmap/README.md) what's planned.

## Acknowledgements

Many thanks to [Sacha Chua](https://sachachua.com), who has shared her Emacs knowledge with the community for many years, among them the speech recognition setup that got Earwig started.

Also a big thank you to [Erik Präntare](https://github.com/ErikPrantare) of the [Emacslisten](https://emacslisten.org/) project for his work on [phony.el](https://github.com/ErikPrantare/phony.el), which provides the grammar that enables the many ways you can\ talk to Earwig.

## License

Distributed under the terms of the GNU General Public License Version 3. See `LICENSE` for details.
