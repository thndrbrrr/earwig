# Earwig tutorial

This tutorial teaches you to write and edit by voice with Earwig, one step at a time. It starts with plain dictation and the few commands that come up all the time, and works up to editing a whole outline without stopping dictation. Each lesson has exercises to say out loud and shows what you should get.

The [README](../README.md) covers installing and setting up Earwig, and the [manual](manual.md) is the full reference. Allow about an hour for the whole tutorial, or do a part at a time: Parts 1 to 3 are what you'll use every day.

## Contents

- [Before you start](#before-you-start)
- Part 1, talking
  - [Lesson 1: Your first words](#lesson-1-your-first-words)
  - [Lesson 2: Punctuation and breaks](#lesson-2-punctuation-and-breaks)
  - [Lesson 3: Fixing as you go](#lesson-3-fixing-as-you-go)
  - [Lesson 4: Commands on their own](#lesson-4-commands-on-their-own)
- Part 2, structure
  - [Lesson 5: Headings and lists while you talk](#lesson-5-headings-and-lists-while-you-talk)
- Part 3, a verb and a target
  - [Lesson 6: Verbs](#lesson-6-verbs)
  - [Lesson 7: Units and counting](#lesson-7-units-and-counting)
  - [Lesson 8: Filters and nesting](#lesson-8-filters-and-nesting)
  - [Lesson 9: Spans](#lesson-9-spans)
- Part 4, moving around
  - [Lesson 10: Going places](#lesson-10-going-places)
  - [Lesson 11: Continuing and rewriting](#lesson-11-continuing-and-rewriting)
- Part 5, changing text
  - [Lesson 12: Replacing](#lesson-12-replacing)
  - [Lesson 13: Formatting](#lesson-13-formatting)
  - [Lesson 14: Moving, copying and wrapping](#lesson-14-moving-copying-and-wrapping)
- Part 6, putting it together
  - [Lesson 15: Commands in a row](#lesson-15-commands-in-a-row)
  - [Lesson 16: Editing without leaving dictation](#lesson-16-editing-without-leaving-dictation)
- Part 7 and on
  - [Lesson 17: When Earwig mishears](#lesson-17-when-earwig-mishears)
  - [Lesson 18: Markdown](#lesson-18-markdown)
  - [Lesson 19: Emacs and Org by voice](#lesson-19-emacs-and-org-by-voice)
- [Cheat sheet](#cheat-sheet)

## Before you start

1. **Check the setup.** Run `M-x earwig-check-setup` until everything is ✓.
2. **Turn Earwig on.** The tutorial is written for hands-free mode, `M-x earwig-listen-mode`, which needs [Pincer](https://github.com/thndrbrrr/earwig-pincer). Without it, `M-x earwig-mode` and the keys do the same: see [Without Pincer](#without-pincer) below.
3. **Start the tutorial.** `M-x earwig-tutorial` shows this guide on the left, read-only, and `notes.org` on the right to dictate into, empty but for a comment on what it's for. It also opens `practice.org` and `practice.md`, the practice text for later lessons. They're fresh copies in a temporary directory, so nothing you do to them matters, and running `M-x earwig-tutorial` again starts over with new ones. Reading this on GitHub? Copy [practice.org](tutorial/practice.org) and [practice.md](tutorial/practice.md) somewhere to practise on.

### How to read the exercises

- **Say** is what you say, in one go. *(pause)* means stop talking for a moment, about a second and a half.
- **You get** is what the buffer should look like afterwards. Only the part that changed is shown.
- **Try also** are more to say in the same spirit.
- In `practice.org`, say **"Zelda, undo"** after each exercise, so the next one starts from the practice text as it was. Each command is one undo step.
- **Mind the cursor.** Many exercises count from the cursor ("last sentence", "this item"), and selecting or going somewhere moves it; undo doesn't move it back. Before each exercise, put the cursor back where the lesson says, as "Zelda, go to bottom". If the practice text gets muddled, `M-x earwig-tutorial-reset` starts the buffer you're in over, as it was.

### What you'll see

- The mode line shows **● REC** while Earwig takes dictation and **▶ CMD** while it takes a command. In between, in hands-free mode, a grey **▷ MIC** says Earwig is listening for "Zelda".
- While you talk, your words show in **grey**: that's provisional text, which settles into the buffer at the next pause, sometimes with a word or two changed now that Earwig has heard the whole sentence.
- After "Zelda", what you say shows in **blue** at the bottom of the frame, in the echo area: a command is coming. Your dictation stays in the buffer. The command runs at the pause after it, once it's complete.

### Without Pincer

Hands-free mode needs Pincer. With the keys only, read each lesson like this (on Linux, F7, F8 and F9 in place of Cmd-d, Cmd-f and Cmd-e):

| The lesson says                        | With the keys                                                     |
|----------------------------------------|-------------------------------------------------------------------|
| "Zelda, dictation"                     | tap Cmd-d (or keypad 0) to start dictating                        |
| "Zelda, stop dictation"                | tap Cmd-d again, or say it as written                             |
| "Zelda, …" outside dictation           | tap Cmd-f (or keypad Enter), say the command without "Zelda", pause |
| "Zelda, …" while dictating             | the same words, but pause for a moment before "Zelda"             |

---

## Part 1: Talking

### Lesson 1: Your first words

You're in `notes.org`, the buffer on the right, with the cursor below its comment.

**Say:**

> Zelda, dictation. *(pause)*
> Um, so this weekend we're going to the lake. *(pause)*
> I think we should leave early. *(pause)*
> Zelda, stop dictation.

**You get:**

```org
So this weekend we're going to the lake. I think we should leave early.
```

- "Zelda, dictation" (or "Zelda, start dictation") starts dictation where the cursor is, and "Zelda, stop dictation" ends it. You'll use these two all the time. "Zelda, continue" starts it too; [Lesson 11](#lesson-11-continuing-and-rewriting) shows what more it can do.
- "Um" and "uh" are dropped. Capitals and the period come by themselves, and the second sentence goes on after the first with a space.
- Talk the way you'd talk to someone taking notes for you: whole sentences, at an even pace. Earwig hears words best in context, so it's better to say a sentence in one go than word by word.

**Dictation follows the cursor.** Start dictating again, then click somewhere else in the text and keep talking: what you say next goes there. You'll learn to move the cursor by voice in [Lesson 10](#lesson-10-going-places).

**Remember:** "Zelda, dictation" to start, "Zelda, stop dictation" to end. Manual: [Hands-free mode](manual.md#hands-free-mode).

### Lesson 2: Punctuation and breaks

Earwig writes the periods and commas it hears in your voice. Say punctuation when you want to be sure, or want something it can't hear, like a colon.

Start on a line of your own, after what you said in Lesson 1: say "Zelda, go to bottom", then "Zelda, dictation", and begin with "New paragraph".

**Say:**

> New paragraph. *(pause)*
> Dear Sam comma thanks for the map period *(pause)*
> Did you get the keys question mark *(pause)*
> New paragraph. *(pause)*
> We need three things colon bread comma cheese and apples period

**You get**, below Lesson 1's sentences and a blank line:

```org
Dear Sam, thanks for the map. Did you get the keys?

We need three things: bread, cheese and apples.
```

| Say                                              | Gives                       |
|--------------------------------------------------|-----------------------------|
| comma, period, colon, semicolon                  | `,` `.` `:` `;`             |
| question mark, exclamation mark                  | `?` `!`                     |
| open paren, close paren                          | `(` `)`                     |
| em dash, ellipsis                                | `—` `…`                     |
| new line, new paragraph                          | a line break, a blank line  |
| new sentence                                     | a capital for the next word |

- **"new line", "new paragraph" and "new sentence" need a pause, or punctuation, before them.** Mid-sentence, "we need a new line here" stays words.
- **"literal"** keeps a word as a word: "the trip took a literal period of time" gives `the trip took a period of time`.

**Try also:**

> Quote, see you there, exclamation mark quote, she said.

```org
"See you there!" she said.
```

"quote" opens a quote, or closes the one that's open.

**Remember:** say the punctuation you want; pause before "new paragraph". Manual: [Spoken punctuation](manual.md#spoken-punctuation).

### Lesson 3: Fixing as you go

You'll misspeak, change your mind, and pause in the middle of a sentence. None of it needs the keyboard, or stopping dictation: say "Zelda" and the fix, and carry on talking.

**Taking it back.** Start dictation at the bottom again, as in Lesson 2, and say:

> New paragraph. *(pause)*
> We leave on Friday. *(pause)*
> Maybe Saturday. *(pause)*
> Zelda, scratch that.

```org
We leave on Friday.
```

"scratch that" takes back what you dictated last, up to the pause before it. That pause has to be long enough, about a second and a half (`earwig-dictation-pause`): you can see it is when the grey provisional text turns into ordinary text. A shorter pause ends nothing, so "We leave on Friday. Maybe Saturday." said with only a breath between goes in as one piece, and "scratch that" takes back both sentences. "Zelda, undo" takes back more: everything since the last command, and saying it again goes further back.

**A false start.**

> We leave on Friday after work, or maybe not. *(pause)*
> Zelda, delete last three words.

```org
We leave on Friday after work.
```

**Redoing the end of what you said.** Changed your mind about the last few words? Go back to the word where it went wrong, and say it again from there:

> We should rent a boat on Sunday. *(pause)*
> Zelda, rewrite from boat. *(pause)*
> canoe on Saturday

```org
We should rent a canoe on Saturday.
```

"rewrite from WORDS" deletes from the last place you said WORDS up to the cursor, period and all, and you go on dictating in its place: no need to count words. Earwig fits what you say in, without a capital, and the period comes back. "Zelda, rewrite back to boat" does the same, and outside dictation either starts dictation. To redo the whole sentence, "Zelda, rewrite last sentence".

**A sentence a pause split in two.** Pausing to think in mid-sentence ends a sentence there. Mend it:

> We should stop for. *(pause)*
> Dinner on the way. *(pause)*
> Zelda, join last sentence.

```org
We should stop for dinner on the way.
```

**Try also:** "I think so", *(pause)*, "then we go", *(pause)*, "Zelda, join last sentence with comma" gives `I think so, then we go.`

**Changed your mind halfway through a command?** End it with "cancel" or "never mind", and nothing runs: "Zelda, delete last three words, never mind".

**Remember:** "scratch that", "delete last N words", "rewrite from WORDS", "join last sentence", "join last N sentences", "undo". Manual: [Commands while dictating](manual.md#commands-while-dictating).

### Lesson 4: Commands on their own

Outside dictation, "Zelda" and a command runs the command. Stop dictation first ("Zelda, stop dictation"), and say:

> Zelda, go to top.

> Zelda, go to bottom.

- A command runs when you pause after it, once Earwig has heard a complete command. If it isn't complete yet, as in "Zelda, go to line", it waits a little longer for the rest.
- Say "Zelda" again in the middle of a command to start over.
- **"Zelda, what can I say"** lists every command. Keep it in mind for when you forget one.

**Remember:** outside dictation, "Zelda" plus a command; inside dictation, the same. Manual: [How a command is recognized](manual.md#how-a-command-is-recognized).

---

## Part 2: Structure

### Lesson 5: Headings and lists while you talk

In Org and Markdown you can dictate an outline in one go. At the start of a sentence, these start a heading or a list item, without "Zelda":

| Say             | Starts                                    |
|-----------------|-------------------------------------------|
| new heading     | a heading at the level of the one you're under |
| new subheading  | a heading one level deeper                |
| new item        | a list item                               |
| new sub item    | a list item one level deeper              |
| new checkbox    | a list item with `[ ]`                    |

In `notes.org`, go to the end ("Zelda, go to bottom"), start dictation, and say, pausing at each line:

> New heading. Weekend at the lake. We leave on Friday. *(pause)*
> New subheading. Packing. *(pause)*
> New item, sleeping bags. *(pause)*
> New item, sunscreen. *(pause)*
> New sub item, the strong one. *(pause)*
> New heading. Food. *(pause)*
> New checkbox, bread. *(pause)*
> New checkbox, cheese.

**You get:**

```org
* Weekend at the lake
We leave on Friday.
** Packing
- Sleeping bags
- Sunscreen
  - The strong one
** Food
- [ ] Bread
- [ ] Cheese
```

- The first sentence after "new heading" is the heading; what follows is its text. Headings and items get a capital and lose their period.
- The pauses are only to give you time to think. "New heading. Packing. New item, sleeping bags. New item, sunscreen." in one breath works too.
- Pause before "new heading" and the others, or put a period before them. Mid-sentence, "we need a new item for the list" stays words.

**Remember:** "new heading", "new item" at the start of a sentence; no wake word. Manual: [Headings and lists](manual.md#headings-and-lists-org-and-markdown).

---

## Part 3: A verb and a target

From here on, most exercises are in `practice.org`. Switch to it: click in the window on the right and `C-x C-f practice.org RET`. It holds this plan:

```org
#+TITLE: Weekend at the lake
#+STARTUP: showeverything

* Plan
We leave on Friday after work. The drive takes about three hours. We should stop for dinner on the way.

Sam wants to go hiking on Saturday. Alex would rather rent a boat. Maybe we can do both.
* Packing
- Sleeping bags
- Sunscreen
- Rain jackets
- Board games
- Coffee
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
* Open questions
- Who brings the tent?
- Do we need a fishing license?
* TODO Book the cabin
The [[https://example.com/cabins][cabin booking page]] lists two cabins. The small one has a fireplace.
```

Start with "Zelda, go to bottom", and remember "Zelda, undo" after each exercise.

### Lesson 6: Verbs

Almost every editing command is a **verb** and a **target**: what to do, and what to do it to. You've already used one: "delete last three words".

| Verb       | Does                                            |
|------------|-------------------------------------------------|
| select     | selects it                                      |
| delete     | deletes it, tidying the spaces left behind      |
| cut, copy  | into the kill ring                              |
| capitalize | first letter of each word upper case            |
| uppercase, lowercase, title case |                           |

The simplest target is **words in the buffer**: say them, and Earwig finds the nearest place they appear.

**Say:**

> Zelda, capitalize hiking.

```org
Sam wants to go Hiking on Saturday.
```

**Say:**

> Zelda, delete last sentence.

```org
The [[https://example.com/cabins][cabin booking page]] lists two cabins.
```

**Try also (after "Zelda, undo", and "Zelda, go to bottom" before each):**

- "Zelda, select last two words": selects `a fireplace`.
- "Zelda, title case the heading with open questions": `* Open Questions`.
- "Zelda, uppercase the word coffee": `- COFFEE`. "the word" (or just "word") means that the words that follow are words to find, for words that mean something else in a command, like "this", "next", "it" or "everything": "Zelda, delete it" deletes what went in last, "Zelda, delete word it" the word `it`.

**"that"** is the selection, or else what went in last: your last dictation, or what a command put in. "Zelda, select hiking", then "Zelda, uppercase that".

**Deselect.** "Zelda, deselect" (or "unselect", or "clear selection") drops the selection and leaves the cursor where it is.

**Remember:** verb + target; the target can be words you see. Manual: [Editing: a verb and a target](manual.md#editing-a-verb-and-a-target).

### Lesson 7: Units and counting

Words you see are one kind of target. The other is a **unit** of the buffer, counted from where you are.

- **Units:** word, sentence, paragraph, line, heading, section, item, checkbox, link.
- **Counts:** this, next, last, previous, first, second, third…, second to last, every; and "last three", "first two".

Put the cursor in the first paragraph:

> Zelda, go after three hours.

The cursor is now after `three hours`. **Say** each of these, and watch what's selected. Selecting moves the cursor, so say "Zelda, go after three hours" again before each one:

| Say                                           | Selects                                    |
|-----------------------------------------------|--------------------------------------------|
| Zelda, select this sentence                   | `The drive takes about three hours.`       |
| Zelda, select next sentence                   | `We should stop for dinner on the way.`    |
| Zelda, select last sentence                   | `We leave on Friday after work.`           |
| Zelda, select the third word                  | `takes`, the third word of this sentence   |
| Zelda, select this paragraph                  | the whole first paragraph                  |
| Zelda, select this section                    | the heading `Plan` with both paragraphs    |
| Zelda, select next heading                    | `Packing`                                  |

- **"last" means just before the cursor**: the most common correction while you dictate. The sentence the cursor is in, even right before its period, isn't the last one; right after the period, it is. "the first word" is the first of this sentence.
- **Each unit counts in what it's in:** a word in its sentence, a sentence in its paragraph, an item in its list.

 Now into the list:

> Zelda, go after jackets.

Again, say it before each of these, and "Zelda, undo" after the ones that change the text:

| Say                                           | Does                                        |
|-----------------------------------------------|---------------------------------------------|
| Zelda, select this item                       | selects `- Rain jackets`                    |
| Zelda, select next item                       | selects `- Board games`                     |
| Zelda, select the first two items             | selects `Sleeping bags` and `Sunscreen`     |
| Zelda, uppercase this line                    | `- RAIN JACKETS`                            |
| Zelda, uppercase the third through fifth items | `RAIN JACKETS`, `BOARD GAMES`, `COFFEE`    |

**Remember:** QUANTITY + UNIT: "last two words", "this sentence", "the third item". Manual: [Units, quantities and filters](manual.md#units-quantities-and-filters).

### Lesson 8: Filters and nesting

You don't have to go somewhere to work on it. Pick a unit by its words with a **filter**, and nest units with **in** or **of**.

- **Filters:** with, without, starting with, ending with WORDS.
- **Nesting:** "the first word of every item in the section with packing": each part is counted inside the next.

From anywhere in `practice.org`:

**Say:**

> Zelda, delete the sentence with dinner.

```org
We leave on Friday after work. The drive takes about three hours.
```

**Say:**

> Zelda, delete the last item of the section with open questions.

```org
* Open questions
- Who brings the tent?
```

**Say:**

> Zelda, uppercase the first word of every item in the section with open questions.

```org
- WHO brings the tent?
- DO we need a fishing license?
```

**Try also:**

- "Zelda, select the item with coffee".
- "Zelda, select the second sentence of the paragraph with hiking": `Alex would rather rent a boat.`
- "Zelda, delete every checkbox with cheese".
- "Zelda, select the third item of the section with packing": `- Rain jackets`.
- "Zelda, capitalize each of hiking boat and dinner": three words at once.

A section is a heading with everything under it, subheadings too. So "every item in the section with packing" includes the checkboxes under Food.

**Checking things off.** "check", "uncheck" and "toggle" take a target too:

> Zelda, check the item with cheese.

```org
** Food
- [ ] Bread
- [X] Cheese
```

| Say                                                  | You get                                    |
|------------------------------------------------------|--------------------------------------------|
| Zelda, toggle bread                                  | `- [X] Bread`: words are the item they're in |
| Zelda, check every checkbox in the section with food | all four checked                           |
| Zelda, uncheck all                                   | all of them unchecked again                |
| Zelda, check                                         | the item the cursor is in                  |

An item takes its sub-items with it, and Org keeps its `[2/4]` counters and the `[-]` of a half-done item up to date.

**Remember:** "the UNIT with WORDS", and "PART of PART" as deep as you like. Manual: [Units, quantities and filters](manual.md#units-quantities-and-filters).

### Lesson 9: Spans

A target can run from one place to another.

**Say:**

> Zelda, delete from rather through boat.

```org
Sam wants to go hiking on Saturday. Alex would. Maybe we can do both.
```

A span takes both ends with it, and the period stays. Undo it. Spans that start or end at the cursor are often handier, above all with "rewrite", which deletes and leaves you dictating in its place (more in [Lesson 11](#lesson-11-continuing-and-rewriting)):

> Zelda, go before rather. *(pause)*
> Zelda, rewrite the rest of the sentence. *(pause)*
> prefer a canoe period *(pause)*
> Zelda, stop dictation.

```org
Sam wants to go hiking on Saturday. Alex would prefer a canoe. Maybe we can do both.
```

"rewrite" deletes what "delete" would, the period too, so say "period" where you want one: in the middle of a line, Earwig drops the period it heard in your voice, as it does wherever you dictate. A target that stops short of the period, as "until boat" does, leaves it there.

Undo, say "Zelda, go before rather" again, and try these:

| Say                                              | You get                                        |
|--------------------------------------------------|------------------------------------------------|
| Zelda, delete until boat (or "till boat")        | `Alex would. Maybe we can do both.`            |
| Zelda, rewrite until boat, then say "prefer a canoe" | `Alex would prefer a canoe. Maybe we can do both.`: the period stayed |
| Zelda, delete back to the start of the sentence  | `Rather rent a boat. Maybe we can do both.`    |
| Zelda, select from Sam through boat              | selects `Sam wants … rent a boat`              |

"until", "till" and "to" all go on from the cursor. "to" wants a part of the buffer, as "to the end of the sentence", not words alone, as so many phrases start with "to": "Zelda, delete to go" deletes the words `to go`.

**Remember:** "A through B", "until / till X", "to the end of X", "back to X" (or "from X"), "the rest of the sentence". Manual: [Editing: a verb and a target](manual.md#editing-a-verb-and-a-target).

---

## Part 4: Moving around

### Lesson 10: Going places

"go" moves the cursor, with any target, and dictation goes where it goes.

| Say                                                | Goes                                        |
|----------------------------------------------------|---------------------------------------------|
| Zelda, go after three hours                        | right after `three hours`                   |
| Zelda, go before boat                              | right before `boat`                         |
| Zelda, go to the end of the paragraph with hiking  | after `both.`                               |
| Zelda, go to the start of the section with packing | before `* Packing`                          |
| Zelda, go to the heading with food                 | before `Food`                               |
| Zelda, go to the next link                         | before the cabin link, from above it        |
| Zelda, go to the last item of this list            | from `Rain jackets`, before `- Coffee`      |
| Zelda, go to line five                             | before `We leave on Friday`                 |
| Zelda, go back                                     | back to where you were before the last "go" |

**Say:**

> Zelda, go after three hours.
> Zelda, dictation. *(pause)*
> or four with traffic *(pause)*
> Zelda, stop dictation.

```org
We leave on Friday after work. The drive takes about three hours or four with traffic. We should stop for dinner on the way.
```

Dictated before a period, the words go in before it, without a capital: Earwig fits what you say to where it goes.

"go to" goes to the start of a part of the buffer. "Zelda, go to line" on its own waits for the number, and "Zelda, go to heading" lets you pick one from a list.

**Next one.** "Zelda, select cabin" selects the nearest `cabin`; "Zelda, next one" goes on to the next. It steps through headings, items and links too. From the plan's first paragraph:

> Zelda, go to the next heading. *(pause)*
> Zelda, next one. *(pause)*
> Zelda, next one. *(pause)*
> Zelda, previous one.

The cursor goes to `Packing`, `Food`, `Open questions`, and back to `Food`. With a filter it stays with it: after "go to the item with tent", "next one" is the next item with tent, and says so when there's none.

**Remember:** "go before / after TARGET", "go to the next heading", "go to the end of TARGET", "next one", "go back". Manual: [Moving and other editing](manual.md#moving-and-other-editing).

### Lesson 11: Continuing and rewriting

"go" and then "dictation" is so common that "continue" does both: it goes somewhere and starts dictating there. Said while you're already dictating, it moves where the rest goes. On its own, "continue" starts dictating at the cursor, as "dictation" does.

**Say:**

> Zelda, go after three hours.
> Zelda, continue this sentence. *(pause)*
> or four with traffic

That gives the same as in Lesson 10: "continue this sentence" goes to the end of the sentence, before its period, wherever the cursor is in it. Stop dictation and undo, then try these:

| Say                                                | Dictation goes                                    |
|----------------------------------------------------|---------------------------------------------------|
| Zelda, continue last sentence                      | before the period of the sentence before          |
| Zelda, add to the paragraph with hiking            | at the end of that paragraph, as a new sentence   |
| Zelda, continue after the paragraph with hiking    | a new paragraph after it                          |
| Zelda, continue at the start of this sentence      | before its first word: "Honestly," gives `Honestly, the drive takes…` |
| Zelda, continue where I left off                   | where your last dictation ended                   |

**Rewriting** deletes something and leaves you dictating in its place. "go back" returns to where you were.

> Zelda, go to bottom. *(pause)*
> Zelda, rewrite last sentence. *(pause)*
> It sleeps four. *(pause)*
> Zelda, go back.

```org
The [[https://example.com/cabins][cabin booking page]] lists two cabins. It sleeps four.
```

**Rewriting from a word.** "rewrite from WORDS", from [Lesson 3](#lesson-3-fixing-as-you-go), works anywhere, not only at the end of what you just said: it deletes from WORDS up to the cursor, so go to where the rewrite should end first.

> Zelda, go after boat. *(pause)*
> Zelda, rewrite from rent. *(pause)*
> take the canoe *(pause)*
> Zelda, stop dictation.

```org
Sam wants to go hiking on Saturday. Alex would rather take the canoe. Maybe we can do both.
```

The period after "boat" was after the cursor, so it stays: don't say one.

**Try also:** "Zelda, go before would", then "Zelda, rewrite the rest of the sentence", and say "wants to fish period": `Alex wants to fish.`

**Adding to another section and coming back:**

> Zelda, go into the heading with food. *(pause)*
> New checkbox, pasta. *(pause)*
> Zelda, go back.

```org
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
- [ ] Pasta
```

**Remember:** "continue TARGET", "rewrite TARGET", "rewrite from WORDS", "go back". Manual: [Continuing somewhere else](manual.md#continuing-somewhere-else).

---

## Part 5: Changing text

### Lesson 12: Replacing

**Say:**

> Zelda, replace Friday with Thursday.

```org
We leave on Thursday after work.
```

| Say                                                   | Replaces                                          |
|-------------------------------------------------------|---------------------------------------------------|
| replace A with B                                      | the nearest A                                     |
| replace A with B everywhere, replace every A with B   | every A in the buffer                             |
| replace A with B in PART                              | every A in a part: "in this paragraph"            |
| replace PART with B                                   | a whole unit: "replace the last sentence with it sleeps four" |

**Try also:**

- "Zelda, replace cabin with cottage everywhere": the heading and the link both say `cottage`; `cabins` stays, as words match whole.
- "Zelda, replace the second item of the section with open questions with who brings the stove": `- Who brings the stove?`, question mark kept.
- "Zelda, replace the second word of the heading with open questions with issues": `* Open issues`.

**Remember:** "replace A with B", with "everywhere" or "in PART". Manual: [Replacing](manual.md#replacing).

### Lesson 13: Formatting

"format STYLE TARGET" marks text up, with any target: bold, italic, underline, code, verbatim, strike through. "plain" takes markup off.

**Say:**

> Zelda, format bold fireplace.

```org
The small one has a *fireplace*.
```

**Try also** ("Zelda, go to bottom" first, for "last sentence"):

- "Zelda, format italic last sentence": `/The small one has a fireplace./`
- "Zelda, format strike through the item with coffee": `- +Coffee+`
- "Zelda, format code the word cabins": `~cabins~`
- "Zelda, format bold the first word of every item in the section with packing": nine items at once, bullets and checkboxes left alone.
- Say "Zelda, format bold fireplace" twice: the second time takes the bold off.

**Remember:** "format STYLE TARGET". Manual: [Formatting](manual.md#formatting).

### Lesson 14: Moving, copying and wrapping

Moving takes two targets: what, and where. Where is "before", "after", "under" (as the last one inside), or "to the start / end of".

**Say:**

> Zelda, move the item with coffee under the heading with food.

```org
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
- Coffee
```

What moves goes as what it is: an item as an item, a section with everything under it.

**Try also**, with "Zelda, undo" after each, and "Zelda, go to bottom" before the ones with "last" and "this":

| Say                                                              | Does                                          |
|------------------------------------------------------------------|-----------------------------------------------|
| Zelda, move the item with coffee before the item with sunscreen  | Coffee becomes the second item                |
| Zelda, move the section with open questions after the section with plan | the whole section, both items with it  |
| Zelda, move last sentence to the start of this paragraph         | `The small one has a fireplace. The [[…]] lists two cabins.` |
| Zelda, swap the item with bread with the item with apples        | they trade places                             |
| Zelda, swap Friday with Saturday                                 | two words trade places                        |
| Zelda, copy the item with sunscreen under the heading with open questions | a copy there, the original stays     |
| Zelda, duplicate the item with coffee                            | a second `- Coffee` right after it            |
| Zelda, wrap fireplace in quotes                                  | `"fireplace"`                                 |
| Zelda, wrap last two words in parentheses                        | `(a fireplace)`                               |
| Zelda, wrap after work in commas                                 | `We leave on Friday, after work.`             |

**New headings and items somewhere else.** "new item", "new checkbox", "new heading" and "new paragraph" also go before, after or under a target, as commands, and then you dictate it:

> Zelda, new item under the item with board games. *(pause)*
> Cards

```org
- Board games
  - Cards
```

**"that" after a move** is what went in, so you can go on working on it:

> Zelda, duplicate the item with coffee and then replace coffee with tea in that.

```org
- Coffee
- Tea
```

**Remember:** "move / copy TARGET before / after / under TARGET", "swap A with B", "wrap TARGET in PAIR". Manual: [Moving, copying and wrapping](manual.md#moving-copying-and-wrapping).

---

## Part 6: Putting it together

### Lesson 15: Commands in a row

Say several commands in one go, and they run one after another. "and then" between them is optional, and helps where the words could be read more than one way.

**Say:**

> Zelda, go to bottom select last sentence format bold.

```org
The [[https://example.com/cabins][cabin booking page]] lists two cabins. *The small one has a fireplace.*
```

**Say:**

> Zelda, replace Friday with Thursday and then replace Saturday with Sunday.

**Say** the README's showpiece, on the lake plan:

> Zelda, move the second through fourth items of the section with packing under the heading with open questions and then format bold the first word of every item in that.

```org
* Packing
- Sleeping bags
- Coffee
** Food
…
* Open questions
- Who brings the tent?
- Do we need a fishing license?
- *Sunscreen*
- *Rain* jackets
- *Board* games
```

Three items picked by position in a section picked by its words, moved, and marked up through "that". Each command is its own undo step, so "Zelda, undo" twice puts it all back.

- A chain stops at the first command that fails, and says why.
- End a chain with "cancel" or "never mind", and none of it runs.

**Remember:** commands chain, with or without "and then"; "that" carries what the last one did. Manual: [Several commands in a row](manual.md#several-commands-in-a-row).

### Lesson 16: Editing without leaving dictation

This is how Earwig is meant to be used: you talk, and when something needs changing, you say "Zelda" and the command, in the same breath, and carry on. Here's a whole session in `practice.org`, notes from a call about the trip. Say it all without touching the keyboard, pausing where marked:

> Zelda, continue after the paragraph with hiking. *(pause)*
> I called Sam today. The cabin has room for six. *(pause)*
> Zelda, replace six with five in last sentence. *(pause)*
> We still need a tent. *(pause)*
> Zelda, new item under the heading with open questions. *(pause)*
> Who brings the stove? *(pause)*
> Zelda, go back. *(pause)*
> Alex will buy the food. *(pause)*
> Zelda, move the item with coffee under the heading with food and then format bold that. *(pause)*
> Zelda, stop dictation.

**You get:**

```org
* Plan
We leave on Friday after work. The drive takes about three hours. We should stop for dinner on the way.

Sam wants to go hiking on Saturday. Alex would rather rent a boat. Maybe we can do both.

I called Sam today. The cabin has room for five. We still need a tent. Alex will buy the food.
* Packing
- Sleeping bags
- Sunscreen
- Rain jackets
- Board games
** Food
- [ ] Bread
- [ ] Cheese
- [ ] Apples
- [ ] Marshmallows
- *Coffee*
* Open questions
- Who brings the tent?
- Do we need a fishing license?
- Who brings the stove?
```

You fixed a number, added a question in another section, came back, and rearranged the packing list, without stopping. In hands-free mode you don't need to pause before "Zelda"; the pauses here just keep it easy to follow.

Now do it with your own words: plan something real in `notes.org`, and edit it as you go.

**Remember:** dictate; "Zelda" and a command; keep dictating. Manual: [Commands while dictating](manual.md#commands-while-dictating).

---

## Part 7 and on

### Lesson 17: When Earwig mishears

**A misheard word.** If Earwig writes a word wrong, put the cursor right after it, press **Cmd-e** (F9 on Linux, or keypad `.`) and type the right one. Earwig fixes it and remembers: from then on, that word comes out right, in dictation and in commands. Names and jargon are worth teaching this way.

**A misheard command.** When Earwig says `No voice command for "sell it last sentence"`:

1. Say "Zelda, fix command". A list opens of the commands you may have meant.
2. Say "Zelda, choose 1" (or the number you meant).
3. Choose whether to learn the correction for that command, for all commands, or not at all. The command runs.

**What did it hear?** `(setopt earwig-log t)` and `M-x earwig-show-log` show each transcription as Earwig heard it and what it did with it.

**Remember:** Cmd-e for words, "fix command" for commands. Manual: [Corrections](manual.md#corrections), [Fixing a misheard command](manual.md#fixing-a-misheard-command).

### Lesson 18: Markdown

Everything so far works in Markdown too (with [markdown-mode](https://github.com/jrblevin/markdown-mode) installed). Switch to `practice.md` (`C-x b practice.md RET`) and try:

| Say                                                         | You get                    |
|-------------------------------------------------------------|----------------------------|
| Zelda, format bold the item with coffee                     | `- **Coffee**`             |
| Zelda, format italic sunscreen                              | `- _Sunscreen_`            |
| Zelda, format underline the word plan                       | `## <u>Plan</u>`           |
| Zelda, move the item with coffee under the heading with plan | Coffee as a list after the plan's paragraph |
| Zelda, swap the section with packing with the section with plan | the two sections trade places |
| Zelda, new checkbox under the heading with open questions   | `- [ ] ` to dictate into   |

Dictated structure works the same: "New heading. Packing. New item, sleeping bags." gives a `#` heading and a `-` list.

**Remember:** same commands, Markdown's markup. Manual: [Formatting](manual.md#formatting).

### Lesson 19: Emacs and Org by voice

A few more for getting around Emacs, back in `practice.org`:

| Say                                       | Does                                                  |
|-------------------------------------------|-------------------------------------------------------|
| Zelda, focus on the section with packing  | shows only that section                               |
| Zelda, show everything                    | shows the whole buffer again                          |
| Zelda, where is the item with coffee      | flashes it, scrolling there if needed                 |
| Zelda, open the link with cabin           | follows the link                                      |
| Zelda, go to bottom, then Zelda, mark done | `* DONE Book the cabin`                              |
| Zelda, schedule for tomorrow              | adds `SCHEDULED:` with tomorrow's date to the entry   |
| Zelda, save                               | saves the buffer                                      |
| Zelda, revert buffer (or "reload")        | rereads the file, after Emacs asks if you've unsaved changes: here, the fresh practice text |
| Zelda, other window                       | the other window                                      |
| Zelda, run command org agenda             | any Emacs command, by name                            |

You can also add voice commands of your own, in a line of Elisp each: see [Commands of your own](manual.md#commands-of-your-own).

That's the tutorial. "Zelda, what can I say" lists everything, and the [manual](manual.md) has the details.

---

## Cheat sheet

| For                     | Say                                                                                  |
|-------------------------|--------------------------------------------------------------------------------------|
| Dictating               | Zelda, dictation · Zelda, start dictation · Zelda, stop dictation                    |
| Punctuation             | comma · period · question mark · colon · new paragraph · new line · literal …        |
| Fixing as you go        | scratch that · delete last N words · rewrite from X · join last sentence · undo · … never mind |
| Structure               | new heading · new subheading · new item · new sub item · new checkbox · check / uncheck / toggle X |
| Verbs                   | select · delete · cut · copy · capitalize · uppercase · lowercase · title case · deselect |
| Targets                 | that · WORDS · the word WORDS · this / next / last N / the third UNIT                |
| Units                   | word · sentence · paragraph · line · heading · section · item · checkbox · link      |
| Filters and nesting     | the item with WORDS · without · starting with · ending with · PART of PART · every   |
| Spans                   | A through B · until / till X · to the end of X · back to X · from X · the rest of the sentence |
| Going                   | go before / after X · go to the next heading · go to the heading with X · go to the end of X · go to top / bottom · go back · next / previous one |
| Continuing              | continue this sentence · continue last sentence · add to X · continue after X · continue where I left off · rewrite X |
| Replacing               | replace A with B · … everywhere · … in PART · replace PART with B                    |
| Formatting              | format bold / italic / underline / code / strike through / plain TARGET              |
| Rearranging             | move X before / after / under Y · copy X under Y · swap A with B · duplicate X · wrap X in quotes |
| Elsewhere               | new item under X · new heading after X · go into X                                   |
| Chains                  | … and then … · that                                                                  |
| Emacs                   | save · revert buffer · switch to X · other window · run command X                    |
| Help                    | what can I say · fix command · choose N                                              |
