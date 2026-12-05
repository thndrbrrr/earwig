# Backlog

Issues, oddities and ideas noticed in passing, to look at later.

<!-- next: B-004 -->

## Open

## Closed

### B-003 · docs, tutorial · Start Notes.org template with a usage comment
2026-12-03 · found while: —

**Closed 2026-12-04:** `docs/tutorial/notes.org` is now the template `M-x earwig-tutorial`
copies. Its comment names lessons 1 to 5 and the end of lesson 16 ("plan something real in
`notes.org`"), which uses it too. Instead of "will not be saved", which isn't so (C-x C-s
saves the temporary copy), it says nothing in it is kept. Point starts below the comment, and
`earwig-tutorial-reset` puts it back there.

The Notes.org template should start out with this text:

```
# Use this buffer for tutorial parts 1 & 2 (lessons 1 through 5).
```

Followed by something like "Buffer will not be saved." (exact wording open).

### B-002 · grammar, review · Keep misheard-command fixes generic, not tied to this machine
2026-12-03 · found while: fixing "Zelda, web claude" heard as "webclaude"

**Closed 2026-12-03:** Nothing in the code was tied to "Zelda" or this machine's commands
except the default wake word and doc examples, and "webclaude" there is now "deletelast".
Irregular verb forms now work for any command's verb, not only Earwig's. Doubled l and s stems
("cancelled") are read too. A sound-alike of a wake word that starts with "hey" ("hay Jarvis")
is now dropped whole (`earwig--drop-wake-word-sound`). Tests cover a custom rule and "hey jarvis".

Review the current fixes in Earwig that handle mispronunciations and misheard commands (e.g.
verb forms in `earwig--command-base-forms`, run-together words in `earwig--split-command-word`,
wake-word handling, and others as applicable) and make sure none of it is specific to the wake word in use ("Zelda") or to
the custom commands defined on this machine (`~/.emacs.d/lisp/my-funcs.el`). Earwig needs to be
generic in its capabilities.

### B-001 · ux, docs · Drop "(Phony rules)" from "Your commands" in "what can I say"
2026-11-26 · found while: adding an auto-stop debug log

**Closed 2026-11-26:** The heading in `earwig-cmd-help` (`earwig-commands.el`) now reads "Your
commands:"; no test or doc quoted the old text.

In the "what can I say" help screen, the "Your commands" section heading shows "(Phony rules)";
remove it.
