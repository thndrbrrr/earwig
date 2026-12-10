# Changelog

## 0.4.2

### Changes to check

- **The tutorial opens in a smaller frame**, `earwig-tutorial-frame-scale` (0.85) of the frame it's started from and centred over it, so that one shows behind it. It used to be 170 columns by 50 lines, or maximized if `default-frame-alist` asks for fullscreen. `earwig-tutorial-frame-parameters` now gives only the frame's name; a `width`, `height`, `left` or `top` you add there still applies.

## 0.4.1

### Changes to check

- **A command given while dictating shows in the echo area**, as one given with a command key does, keeping the buffer for dictation: `earwig-provisional-command-display` is `echo-area` now. `(setopt earwig-provisional-command-display 'buffer)` shows it where the dictation goes, as before.

## 0.4.0

Earwig is hands-free: with [Pincer](https://github.com/thndrbrrr/earwig-pincer), a helper program that listens for the wake word and records, "Zelda" and a command does what a key did. And it runs on Linux, and has a tutorial.

### Changes to check

- **The wake word is "Zelda"**, not "okay": `earwig-wake-words` is `("zelda")`, the word of Pincer's model, `earwig-pincer-model` (`"zelda"`, heard at the score `earwig-pincer-threshold`, 0.025 for it), for hands-free mode and for commands while dictating. With the keys only, `(setopt earwig-wake-words '("okay" "ok"))` keeps "okay".
- **Pincer is the recorder, and ffmpeg no longer records.** `earwig-recorder` is `auto`, `pincer` or `sox`. `auto`, the default, records with [Pincer](https://github.com/thndrbrrr/earwig-pincer) when it finds the program of `earwig-pincer-command`, now `("earwig-pincer")` by default, and with sox otherwise, while Pincer is stopped (`M-x earwig-pincer-stop`), or after it exited or couldn't start, as Earwig then says. Pincer keeps the microphone open, so no word is cut at the start, and its voice activity detector tells speech from noise. The README's setup installs it, and sets `earwig-pincer-command` to its path. ffmpeg recorded too late to keep the first words on macOS, couldn't stream, and wrote its recording too seldom for a command to be shown or stopped at its pause.
  - If you set `earwig-recorder` to `ffmpeg`, set it to `auto` or `sox`; recording says so until you do.
  - If you have Pincer on your path, or set `earwig-pincer-command` only for `earwig-listen-mode`, Pincer now records too, and the microphone stays open while `earwig-mode` is on. `(setopt earwig-recorder 'sox)` keeps sox recording.
- **The pause settings are renamed**, after what you do rather than how Earwig works, with no aliases. If you set any, set the new one instead:
  - `earwig-stream-pause` is now `earwig-dictation-pause`.
  - `earwig-command-auto-stop` is now `earwig-command-pause`. Set to nil, it stopped commands only with their key: that's `(setopt earwig-command-key-stops-at-pause nil)` now.
  - `earwig-command-auto-stop-incomplete` is now `earwig-unfinished-command-pause`.
- **"add to TARGET" dictates now:** it goes where "go into TARGET" goes, as before, and starts dictation there, as "continue TARGET" does. "go into" only moves.
- **One log:** `earwig-log-transcriptions` and `earwig-log-commands` are gone; set `earwig-log` instead, and `M-x earwig-show-log` shows it. Transcriptions and commands are logged to *earwig-log* now, not *Messages*.
- **"new line", "new paragraph" and "new sentence" need a pause before them** in dictation, as "new heading" and "new item" do: at the start of what you say after a pause, or after punctuation, said or Orukeet's ("That's all, new paragraph", "Done period new line"). Mid-sentence, "we need a new line here" stays words. "literal" still keeps one as words anywhere.
- **"last sentence" from just before a period is the one before:** the cursor is still inside the sentence there, so in `One. Two|.` "continue last sentence", "delete last sentence" and "select last two sentences" start from `One.`. Right after the period, `Two.` is the last one, as before.
- **The wake word is never dictated:** "Zelda" in dictation, even mid-sentence where Pincer didn't hear it, isn't inserted, nor what follows it: that's a command, run once the dictation before it is in, or "No voice command for …". "literal Zelda" dictates it.
- **"rewrite" starts dictation** once it has run, unless it's going on, as "continue" does: "Zelda, rewrite last sentence" and keep talking.
- **The end of a span is looked for from its start:** in "rewrite from other through the end of that sentence", "that sentence" is the one with "other" in it, not the one at the cursor. "from budget through the end of this paragraph" ends at the end of budget's paragraph.

### New

- **Hands-free mode** (`earwig-listen-mode`): Pincer keeps the microphone open and listens for the wake word on your computer, and "Zelda" and a command runs it, without a key; the speech server only transcribes once it hears the wake word. The README's configuration turns it on. See [Hands-free mode](docs/manual.md#hands-free-mode).
- **▷ MIC in the mode line** while hands-free mode listens for the wake word, in grey (`earwig-mode-line-listening`), with ● REC, ▶ CMD and … STT in its place while Earwig records or transcribes. `earwig-listening-icon` changes the icon.
- **Linux.** Earwig runs on Linux, tried on Debian 13 with PulseAudio (through PipeWire), recording with Pincer and with sox. The README's setup covers macOS and Linux. The keys are F7, F8 and F9 in place of Cmd-d, Cmd-f and Cmd-e, as the desktop keeps Super for itself.
- **A tutorial:** `M-x earwig-tutorial` teaches Earwig step by step, from your first dictated sentence to restructuring an outline without leaving dictation. It opens a frame of its own (`earwig-tutorial-frame-parameters`) with the guide, [docs/tutorial.md](docs/tutorial.md), beside an Org buffer to dictate into, empty but for a comment on which lessons it's for, and opens fresh copies of an Org and a Markdown file to practise the commands on, the Org one shown in full; running it again starts over. `M-x earwig-tutorial-reset` starts the buffer you're in over.
- **Dictation stops by itself once nothing has been said for a while**, `earwig-dictation-silence-timeout` (120 s), and never while you keep talking, however long. With Pincer recording, it no longer stops after `earwig-recording-timeout` (300 s) regardless, which is now only for commands and dictation without streaming.
- **Commands while dictating run once complete.** After the wake word, a complete command runs after `earwig-command-pause` of silence, as its provisional text has it, without being transcribed again. `earwig-wake-word-commands-end-at-pause` turns it off.
- **No pause before a command while dictating, with Pincer.** With `earwig-listen-mode` and `pincer` as `earwig-recorder`, the wake word cuts the dictation where you said it and starts a command, even in the same breath. The wake words are `earwig-wake-words` then, and must be the words of Pincer's model. See [Hands-free mode](docs/manual.md#hands-free-mode), with `earwig-wake-word-keeps-provisional-text` and `earwig-repeated-wake-word`.

- **Speech told from noise by Pincer's voice activity detector (experimental).** While Pincer records, Earwig goes by where its VAD (Silero VAD) says speech starts and ends, rather than by how loud the sound is: with music, TV or a fan in the background, segments and commands end at your pauses, and dictation stops for silence. Only the speech of each segment, with `earwig-vad-margin` (0.3 s) around it, is sent to the speech server, and speech the VAD scored below `earwig-vad-min-score` (0.5) counts as noise. While the pause after a command is listened for, it's previewed only after new speech, with sox too. Needs a Pincer with its VAD; `--no-vad` in `earwig-pincer-command`, or sox recording, keeps the loudness test. See [Telling speech from noise](docs/manual.md#telling-speech-from-noise).
- **A log of what Earwig hears and does** (`earwig-log`, `M-x earwig-show-log`): each transcription with how long it took for how much audio, where dictation was cut and why, each step of the cleanup that changed a transcription (filler words, corrections, spoken punctuation, fitting it to where it goes), the wake word and how a command was told from the dictation, Pincer's events, and the commands run, each with the time. See [The log](docs/manual.md#the-log).
- **"continue" goes somewhere and dictates there:** "continue this sentence" (before its period), "continue last / next sentence", "continue paragraph", "continue after / before this sentence" (a new one), "continue after this paragraph / item", "continue at the start of this sentence", "continue where I left off", "continue at the top / bottom", and "continue" alone; "add to" and "add before / after" say the same. Dictation starts once the command has run, unless it's going on already. See [Continuing somewhere else](docs/manual.md#continuing-somewhere-else).
- **`M-x earwig-pincer-stop`** stops Pincer and closes the microphone, even when Pincer is the recorder; it stays stopped until `M-x earwig-pincer-start` or `earwig-listen-mode` starts it again, with `earwig-pincer-command` as it is then, so a new model takes effect. While it's stopped, Earwig records with sox, with `earwig-recorder` set to `auto`; set to `pincer`, recording says Pincer is stopped.
- **"stop dictation"** (or "stop dictating") ends dictation by voice, said after the wake word: in hands-free mode (`earwig-listen-mode`, with Pincer), dictation can start and end without a key.
- **"fix command"** (or "fix that command", "learn command correction", `M-x earwig-fix-command`) teaches Earwig a misheard command: after "No voice command for …", choose what you meant from a list of the closest commands, or type it, and the words that differ are learned, for that command or for all, in `earwig-corrections-commands-learned`. It works for commands of your own without changing their patterns; "fix command" followed by the command as it's misheard fixes one before it fails. See [Fixing a misheard command](docs/manual.md#fixing-a-misheard-command).
- **Choosing from a list by voice:** "choose N" or "number N", and where several can be chosen "choose 1 and 3", "choose all", "uncheck all" (or "clear choices") and "done"; "close choices" closes it. `earwig-choose` is there for code of your own too. See [Choosing from a list](docs/manual.md#choosing-from-a-list).
- **"check N", "uncheck N", "toggle N"** in a list to choose several from mark, unmark or toggle items; "check all" and "uncheck all" all of them, rather than the buffer's checkboxes, while it's open.
- **Targets from the cursor:** "here" (or "the cursor") is the word the cursor is in, or where it is, for spans as "delete from here to however". "back to TARGET" goes from the cursor back to TARGET, "until / up to TARGET" on to it, both with it: "rewrite back to middle", "delete until the end of the paragraph". "the rest of PART" goes to its end: "rewrite the rest of the sentence", "delete rest of line". "rewrite back to TARGET" deletes as backspace would: from the cursor back to the start of TARGET, punctuation and all, and nothing after the cursor. In `This is a simple sentence.| There's more.` "rewrite back to simple" takes the period too, and from the middle of a word only the part before the cursor goes.
- **"from TARGET"** alone is "back to TARGET": "rewrite from simple" rewrites from the nearest "simple" before the cursor up to it, "simple" included. With "to", "until" or "through" after "from" in the command, it's a span as before: "copy from simple to the end of the paragraph". "the words from simple" finds those words.
- **"go to PART"** goes to its start: "go to the next heading", "go to the heading with budget", "go to the last item of this list", "go to the next link". "go to line" still waits for its number, and "go to heading" still picks a heading. Words alone go with "go before" and "go after", as before.
- **"next one" and "previous one" step by unit:** after "go to the next heading", "go before the next item" or "select the item with milk", they go on to the next or previous one, as they did for words.
- **"this list"** (or "the list") is the list the cursor is in: "delete the first item of this list".
- **"to" and "till" as "until":** "delete to the end of the line", "delete till however"; "A till B" as "A until B". "to" doesn't take words alone, as many phrases start with it: "delete to do" deletes the words `to do`.
- **"deselect", "unselect", "clear selection"** deactivate the region, or leave evil's visual state; with nothing selected they do nothing, so a chain goes on.
- **"revert buffer", "reload"** (and "revert the file" …) revert the buffer from its file, or refresh Dired and the like. With unsaved changes Emacs asks first, in the minibuffer; not while dictating into the buffer.
- **"check", "uncheck" and "toggle" TARGET** check off checkboxes: "check this item" (with its sub-items), "check milk" (the item it's in), "uncheck every checkbox in this section", "toggle the last checkbox". Without a target, the region's or the item at point's. In Org with Org's own toggling, so `[1/3]` cookies and `[-]` follow. Org's `[-]` counts as a checkbox for the "checkbox" unit now.
- **"dictation"** (or "start dictation") starts dictation at the cursor, as "continue" does: "Zelda, dictation".
- **A command's verb heard in another form** reads as the command: "stopped dictation", "continued", "scratched that", "undid that", "selected last sentence", and "title cased", "titlecased" or "title-cased" for "title case". Speech recognition often hears these, and they read as no command. Only the first word of each command is read so, and only when what was said reads as no command as it is. "stop the dictation" and "continue where I stop" work too. Your own commands' verbs too, irregular ones included: "wrote it down" for your "write it down", "cancelled timer" for "cancel timer".
- **A command's words heard run together** read as the command: "deletelast word" deletes the last word, "websearch owls" runs your "web search owls". Speech recognition often joins two words of a command that aren't one phrase in its grammar. As for verbs, only the first word of each command, and only when what was said reads as no command as it is.
- **Text a command changes flashes** (`earwig-flash`), as what it put in or moved did: a word capitalized, upper-cased or lower-cased, text formatted, each replacement, sentences joined, an Org heading marked done or scheduled. A case verb that changes nothing says so: "\"Sleeping\" is capitalized already".
- **"word WORDS"**, without "the", is those words too: "delete word it" deletes the word `it`, where "delete it" deletes what went in last.

### Fixed

- **A wake word starting with "hey" heard as something like it is dropped whole:** with `earwig-wake-words` '("hey jarvis"), "That's it, hay Jarvis, go to top" dictates "That's it." It dictated "That's it, hay", as only "Jarvis" sounded like the wake word.
- **"wrap" keeps quotes and brackets whole:** "wrap last two words in parentheses" after `a "fireplace"` gives `(a "fireplace")`, not `(a "fireplace)"`. A quote or bracket the text has only one of goes in with it.
- **"scratch that" takes back only what you said since the last pause,** as the tutorial says. While dictating it took back everything since the last command or move: after "We leave on Friday. *(pause)* Maybe Saturday.", both sentences. "undo" still takes back the whole stretch.
- **"next paragraph" and "last paragraph" from inside a paragraph** are the paragraphs after and before it, as for sentences. They were the rest of the paragraph after the cursor, and the part before it.
- **"move TARGET to end of paragraph"**, without "the", no longer looks for the words "end of paragraph"; nor "to start of" or "to beginning of". "continue at end" works too.
- **A click while you say a command** no longer moves it: the command runs where you started it, and dictation goes on where the command leaves point. A click while the command is said doesn't cut it, with or without dictation, and a click into another window doesn't take it there.
- **"No voice command for …" and "Voice command dropped"** show only the first words of what was heard (`earwig-message-command-words`, 8), then how many more there were, as "[14 more words not shown]": dictation taken for a command after a wake word heard by mistake no longer ends up in *Messages*. "fix command" still has all of it.
- **Dictation before a sentence's period** ending with "?" or "!" now ends the sentence with it, instead of losing it; dictation at the start of a sentence that doesn't end one, as "Honestly,", leaves the next word without its capital.
- **"go into this sentence"** goes before its period, so dictation continues the sentence.
- **Keypad 0 and keypad "." on Linux with NumLock off** dictate and correct, as with it on, instead of toggling overwrite mode and deleting a character.
- **"undo" said twice** undid and then redid, as each voice command starts a new undo sequence. It now goes further back each time; "redo" redoes.

## 0.3.0

Voice commands are now rules of a [phony.el](https://github.com/ErikPrantare/phony.el) grammar instead of regexps. That makes commands combine more freely, but changes how you write commands of your own.

### Changes to check

- **Commands of your own** are defined with `phony-defun` now. `earwig-extra-commands` is no longer used: Earwig warns once if it's still set. Rewrite each command as in [Commands of your own](docs/manual.md#commands-of-your-own); the helpers (`earwig-with-input`, `earwig-parse-number`, `earwig-part-range` and the others) are still there.
- **phony.el 4.0.0** is required. It comes from MELPA, and is installed with Earwig when MELPA is in `package-archives`.
- **"next heading", "next item" and "next bullet"** are gone as commands of their own. "the next heading" is a target now; to start a new one, say "new heading" or "new item".
- **Voice commands stop at a pause.** `earwig-command-auto-stop` is 1.5 now instead of nil: a command started with a tap runs after 1.5 s of silence, once it's complete, without tapping the key again. Set it to nil for the old behaviour.
- **"first N UNIT"**, such as "first two words", counts from the start of its container (the sentence, the paragraph, …) instead of meaning "next".

### New

- **Targets that compose:** units with a quantity and a filter, chained with "in" or "of" to any depth: "the first word of the second sentence in the paragraph with moonbase", "every item without done", "the third through fifth words". Headings, sections, items, checkboxes and links are units too. See [Editing: a verb and a target](docs/manual.md#editing-a-verb-and-a-target).
- **Several commands in a row** without "and then": "select last sentence format bold".
- **Rearranging:** move, copy, swap, duplicate, rewrite, wrap and unwrap, and changing the quotes or brackets around text. See [Moving, copying and wrapping](docs/manual.md#moving-copying-and-wrapping).
- **More commands with a target:** "go before / after / to the end of TARGET", "replace TARGET with B", "new heading after TARGET", "new item under TARGET", "go into TARGET", "focus on TARGET", "where is TARGET", "open the link with WORDS".
- **"that"** also means the text a command put in last, which flashes so you see where it went (`earwig-flash`, `earwig-flash-duration`).

### Fixed and improved

- Streaming dictation keeps the speech server, and your fan, quieter: clicks and typing no longer count as speech, and provisional text is asked for less often while the server is slow (`earwig-stream-speech-onset`, `earwig-stream-noise-floor`, `earwig-stream-provisional-share`).
- "last / next N sentences" stay within the current section, and no longer run into an Org planning line or across headings.
- Cutting or deleting no longer leaves stray punctuation ("loud,.") or empty emphasis, brackets or quotes behind.
- Numbered lists are renumbered after moving items, and sub-items keep their indentation.
- Transcriptions with no letters or digits are dropped.
