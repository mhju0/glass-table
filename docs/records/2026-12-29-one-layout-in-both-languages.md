# 1.2 (47) one layout in both languages, and a faster check hook

- **Date:** 2026-12-29 · **Kind:** report
- **Originals:** none kept. Runs are on GitHub Actions; screenshots, frame lists and measuring
  scripts were local. The checks that stay are in the test targets and `tools/line-parity/`.
- **Asked by / for:** the owner, 2026-12-28 and 29: a faster stop hook, another round of
  improvement and cleanup, and natural Korean and English that never change the layout.

## What it was

Build 44 was never submitted, so this is still 1.2. Every text was read in both languages, and
wording or layout changed until switching the language keeps a screen in place (D89).

## Findings and decisions

- **Measuring texts was needed, and not enough.** Before the rewriting 586 of 2,141 sampled
  lesson texts and 626 of 2,233 worked-example and skill texts took another number of lines in
  the other language on a 375 pt iPhone; now none of 12,558 does, laid out by iOS itself. Reading
  the place of every element on 228 screens then still found 61 that moved, because of a heading,
  a label beside a value or a settings row. 226 of 228 now keep every element in place at 375
  and at 402 pt, and the other two differ on purpose.
- **A screen shows one set of numbers.** Texts made from a learner's own numbers were measured in
  31,733 realistic pairs. A review years away, an earlier game, a pot with several winners and two
  skills due at once took a line more in one language, in 1.2 (46) too. `ProgressLineParityTests`
  and `FreeTableLineParityTests` hold them now. iOS draws a size of 12.5 at 13 pt: measure that.
- **Two causes made a layout differ although the texts matched.** `ViewThatFits` in a flexible
  frame and under a press effect rounded its width down, so a Korean term chip stood about 20 pt
  too far right (`GlossaryChipTests`). A panel that hugged its text was as wide as the words:
  panels fill the page now (DESIGN.md).
- **Reading found faults that no measurement would.** "Pair or better" differed by one point
  between answer and bar in about one range out of seven, a worked example never showed its answer,
  another called amber cells green, a question and its example drew the same two cards in a
  different order, and two dialogs sent people to a "History" that does not exist.
- **The last reading needs fresh eyes, one language at a time.** Eight AI readers new to the app
  left 46 remarks on 3,603 pairs. No person has read them all.
- **Right numbers can stand beside wrong words.** Four AI readers recomputed all 18 skills
  with their own code: 8,273 facts, every number shown was right, 28 remarks on the words. Reading
  a bet or check was called stronger or weaker by pairs alone, wrongly in 231 of 900 deals; an
  exact tie graded the fold as wrong. `WorkedExampleTruthTests` reads words against numbers.
- **A saved answer has to keep its step.** Four skills replayed it with step-1 cards after a
  relaunch, in 1.1 too. `WalkthroughPracticeTests` compares both now.
- **A grading rule has to be checked against saved files.** Opening a file grades its open answers
  again, so the new tie rule at first refused a file with such a fold; it counts as right now. A
  file of 1.1 and 1,899 answers it graded are fixtures (ADR 0001). The app models of 1.0, 1.1 and
  1.2 (44) then wrote 56,118 files: this build opens all, changes only those folds and their lesson
  scores, and played 1,475 on to the end.
- **Generated sentences have to be measured over every hand and combination.** Samples of the
  defend chart's reasons fitted, yet 239 of all 1,183 did not. The tests measure all of them.
- **A question hangs on the row that asks, a notice on every page.** The question before a skill
  lesson ahead of the order hung on the Learn page under Extra study, the notice about a failed
  save on the Play page under the 1:1 table: nobody could see them. On Learn's pages the notice
  covered "Back". All of it in 1.1 too. Tests that open a page by a debug hook missed it.
- **iOS 17 needs its own pass over every screen.** Every version had dead rows just above the tab
  bar there, because they stood in a scroll view's inset. Two new `ShareLink`s crashed the app,
  though in no build; `ShareButton` replaces them. "Try one more hand" after the Showdown lesson
  opened nothing until its page also read the value that opens it. Pages built the same way did
  open, so only a run on iOS 17 shows such a fault, and the full suite runs on iOS 26.
- **A SwiftUI button can react to a touch meant for something else**, in 1.1 too. On iOS 17 and 26 a
  swipe back gave the answer beside it. The answer panel ignored its handle and, on iOS 17, kept
  taps from buttons close above it. Since iOS 18 a scroll in a sheet presses its row, and on iOS 17
  a tap that closes a menu pressed what lay below. `TouchTakingDrag` and `MenuShield` end this.
- **A share is proven by what arrives, not by its sheet.** The first `ShareButton` opened the right
  sheet, yet Reminders got a temporary file path on iOS 17, and Files refused the picture on iOS
  26. The full suite now follows a picture to Files.
- **Dialogs and alerts are narrow**, about 180 and 260 pt: eight English texts took a line more.
- **The stop hook ran twice** in 75 of 127 turn endings: the project registered it beside the user
  settings. Now it is registered once, sessions that stop together share one run, and the package
  tests are compiled optimized (D88): 36 s, or 55 s after a rebuild, after a median of 107.6 s.
- **Eight UI failures were not the app's**: a test that read too early, a stalled simulator, a late
  Home button, three lost taps, two missed starts (runs 52639750731, 52699093153, 52743029990,
  52749192294, 52897457918). A shard repeats a test that lost a tap: owner to confirm, D63.

## Outcome

- PR #140 (faster local checks), #141 (the app, tag `v1.2-45` on `ca18bd9`), #142 (swipes and
  drags, tag `v1.2-46` on `4b2e9d1`), #143 (texts with a learner's own numbers, tag `v1.2-47`).
  Upload runs 52817185647, 52945646719 and 53004718862.

## Still open

- Of 1,654 lesson texts 12 pairs still end in a very short last line, in both languages alike.
- At 440 pt 63 of 12,558 sampled texts still take another number of lines in the other language.
  At 375 pt a few texts with rare numbers do: a pot split four ways, nine or more missed
  questions, a pot won with a straight flush, 999 decisions in seven days.
- The rating request cannot be seen in a TestFlight build, only in a development build.
- Store category, name, storefronts, text and pictures are prepared in `docs/submission.md` and
  wait for the owner (D23).
