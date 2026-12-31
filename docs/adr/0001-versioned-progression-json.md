# 0001 · Versioned progression.json

Date: 2026-10-16 · Status: accepted

## Decision

Any new persisted key in `progression.json`, or a new meaning for an existing key,
bumps `ProgressState.currentSchemaVersion`. On first load of an older file the store
copies it byte-for-byte to `progression.schema-<N>-<UUID>.json` before writing the
upgraded file; a failed copy aborts the upgrade and leaves the original in place.
Every shipped shape has a golden fixture in
`GlassTableDrills/Tests/GlassTableDrillsTests/Fixtures/Progression/` that must load,
validate, re-grade and save without losing a key.

Schema 3 (this decision) has the same data as schema 2. It exists to close the gap
described below for files written by builds 30 and later.

## Why

- Silent field loss on downgrade. `quickPlaySessions`, `activeQuickPlaySessionID`,
  `lessonTrend`, `basicsLessonCompleted` and `NodeRecord.best` were added under
  schema 2 and decoded with `decodeIfPresent`. A build that predates a key reads a
  newer schema-2 file as valid, ignores the key, and drops it on its next save. A
  TestFlight rollback or reinstalling an older build would erase that progress
  without any error. A version bump turns the same situation into an
  `unsupportedSchemaVersion` refusal and the recovery screen, with the file intact.
- Shapes become permanent once the App Store ships them. Every shape a user can
  have on disk must keep loading in every later build; fixtures written by the old
  builds themselves are the only check that does not depend on today's code.

## Consequences

- Builds before schema 3 (1.0 build 30 and earlier) refuse a schema-3 file. They
  show the recovery screen (`StoreRecoveryView`) instead of loading it; the file is
  not modified.
- Backup copies accumulate, one per upgrade, and are never deleted by the app.
- The downgrade gap still exists *within* one schema version: an unknown key at the
  current version is dropped on save (`ProgressionGoldenFileTests`
  `testUnknownKeyAtTheCurrentSchemaIsDroppedOnSave`). That is why the rule is
  "every new key bumps", not "unknown keys are preserved".

## Format versions inside the file

| Version | Field | Accepted values | Checked in |
|---|---|---|---|
| File schema | `schemaVersion` | 1…`ProgressState.currentSchemaVersion` (24). Newer files are refused. | `ProgressionStore.decodeAndValidate` (header read before full decode), `validate(_ ProgressState)` and `load`/`upgrade` |
| Lesson session format | `activeNodeSession.formatVersion` | 1…`Curriculum.sessionFormat` (2); 1 = five questions, 2 = three | `ProgressionStore.validate(_ NodeSessionSnapshot)` via `Curriculum.sessionConcepts(for:seed:format:)` |
| Pair lesson content | `pairLesson.contentVersion` | Exactly 1 when `pairLesson` is present | `ProgressionStore.validate(_ ProgressState)` via `PairLessonProgress.isValid` |
| Pair lesson follow-up | `pairLessonFollowUp.contentVersion` | Exactly 1 when `pairLessonFollowUp` is present | `ProgressionStore.validate(_ ProgressState)` via `PairLessonFollowUpProgress.isValid` |
| Unit A content | `unitA.contentVersion` | 1 for the original catalogue; 2 for the revised endings question from schema 24 | `ProgressionStore.validate(_ ProgressState)` via `UnitAProgress.isValid` |
| Unit B content | `unitB.contentVersion` | Exactly 1 when `unitB` is present | `ProgressionStore.validate(_ ProgressState)` via `UnitBProgress.isValid` |
| On-demand course review | `courseReview.contentVersion` | Exactly 1 when present | `CourseReviewSession.isValid(in:)` |
| Table course content | `tableCourse.*.contentVersion` | 1 for the original catalogue; 2 for spaced mastery from schema 15 or chip and journey revisions from schema 24 | `TableCourseProgress.isValid` |
| Practice round format | `activeRound.formatVersion` | 1 (no `level`) or 2 (optional `level` 2…the skill's highest step, D53), with `questionCount` 5 | `ProgressionStore.validate(_ PracticeRound)` |
| Review session format | `activeReviewSession.formatVersion` | exactly 1; optional `levels`, one step (1…3, within the skill's highest) per question (D53) | `ProgressionStore.validate(_ ReviewSessionSnapshot)` |
| Daily-summary format | `dailySummaries[].key.formatVersion`, `recentEvidence[].key.formatVersion` | 1…1,000,000, kept as written; Records compares only equal versions. Optional `key.level` 2…3 (D53); mode and concept "table" for table decisions | `ProgressionStore.validate(_ DailyPracticeSummary)`; `RecordsView` |
| Saved reveal | `reveal.version` inside saved answers | exactly 1 | `SavedDrillReveal.isValid` |
| Opening guide | `pendingFirstLesson.comparisonVersion` | 1…`FirstLesson.currentComparisonVersion` (2); missing reads as 1 | `FirstLessonSnapshot.init(from:)` / `isValid` |
| Placement | `placement.assessmentVersion` | exactly `PlacementGuide.version` (1) | `ProgressionStore.validate(_ PlacementState)` |
| Table rules / bot policy | `tableState.storedRulesVersion`, `storedPolicyVersion`; `recentHands[].rulesVersion`, `policyVersion` | Table rules 1 (refills) or 2 (Quick Game knockouts, schema 19). Policy 1 | `PracticeTableState.validate`; style report filters other versions out |

A new inner version value is a new meaning for an existing key, so it bumps the
schema too. The inner checks stay: they are what rejects an impossible combination
inside an otherwise valid file.

## Grading rules, deals and worked examples

A file stores the seed of an open session and the grade of each answer. Opening it deals
the questions again and grades every answer again; one that comes out differently makes
the whole file unreadable. So a grading rule, a generator, the number of worked examples
and the right answer of a lesson question belong to the format too, although no key
changes.

- `ShippedGradesTests` holds 1,899 answers as version 1.1 graded them, for every skill and
  step. A failure there means that people would lose access to their progress.
- A rule that has to change keeps accepting the old grade (`SavedDrillScore.matches`).
  Where the reason on screen would contradict that grade, the answer is credited when the
  file is opened and the lesson score recorded with it is counted again
  (`creditBreakEvenFolds`). What earlier sessions recorded stays as it was.
- Whatever is written again while a file is opened sorts its keys, so one file always opens
  as one state.

## Schema 6 · Pair lesson pilot

The optional `pairLesson` stores the pilot lesson's question schedule, answers,
draft and retry position. Schema 5 files upgrade with this field absent. A file
that carries the key under an older schema is refused before migration.
Existing format-1 and format-2 lesson sessions keep their saved questions and
grading. The standard pre-upgrade byte copy also applies to schema 5.

## Schema 7 · Pair lesson follow-up

The optional `pairLessonFollowUp` stores the extra hands, their answers and the
scheduled review day. It requires a completed pair lesson run. A replay can
retain follow-up from a previous run. Schema 6 files retain the original
lesson and upgrade with no follow-up state. A finished schema 6 lesson has no
completion date, so follow-up begins with the next completed run. The standard
pre-upgrade copy preserves the schema 6 file byte-for-byte. A file carrying the
new key under an older schema is refused.

## Schema 8 · Unit A

The optional `unitA` stores progress through the five introductory lessons,
including the mixed checkpoint. Old saves upgrade with no Unit A activity and
retain earlier lesson, review and table state. The standard pre-upgrade copy
preserves the schema 7 file byte-for-byte. A file carrying `unitA` under an
older schema is refused.


## Schema 9 · Unit B

The optional `unitB` stores showdown lesson progress, including best-five drafts,
comparison answers, exact corrections and earlier scores. Earlier files upgrade
without Unit B activity. The standard pre-upgrade copy preserves their original
bytes. Passing the existing one-pair lesson can advance B2, and the stored B2
score must be supported by the original lesson record. Fresh practice and due
review stay in the original pair follow-up state.


## Schema 10 · On-demand course review

The optional `courseReview` stores one active lesson, unit or cumulative review.
It holds the scope, seeded activity identities, set cursor, draft, first answers
and exact correction progress. Answer coverage is frozen for the current pass.
Schema 9 upgrades preserve the original bytes before writing the new format.
New review commits use the same atomic save path as lessons and do not update
course clears, mastery or due-review timing.


## Schema 11 · Turns, chips and starting hands

The optional `tableCourse` records a separate cursor, draft, answers and
corrections for each new unit and the guided practice hand. Keys must match their
unit. The guided hand requires a finished chip unit. Each save uses the existing
atomic write path. Files from schema 10 retain their original review state and
receive a byte-for-byte pre-upgrade backup. The new held-out exercises extend the
review catalog while preserving every existing question and seed.


## Schema 12 · Expanded core course and combinations

Schema 12 extends the accepted `tableCourse` units through the capstone and the
combinations elective. It also admits review scopes and skills for those units.
The existing fields and content IDs retain their meaning. The normal upgrade
backs up the schema 11 bytes before writing schema 12, preserving prior unit
drafts and the frozen review. Older schemas cannot contain a new unit or scope.


## Schema 13 · Expected value and board patterns

Schema 13 admits two more `tableCourse` units and their review scopes and
skills. Earlier unit cursors and frozen review activities keep their exact
meaning. An upgrade copies the schema 12 bytes before writing the new
schema. A file with a new elective under an older schema is rejected.

## Schema 14 · All-ins, table context, and independent hands

Schema 14 admits D7/D8, M1–M5 and N1–N3 in three new `tableCourse` units
and accepts their review skill IDs and unit scopes. Earlier units and review
variants keep their order and meaning. A schema 13 upgrade copies the original
bytes and introduces no synthetic lesson completion. The schema 14 golden
fixture covers a saved independent-hand reveal and a mixed-review correction
draft. Appending future skills must preserve old seeded snapshots.

## Schema 15 · Reserved next-day review and versioned mastery lessons

Schema 15 records a due day and completion flag for each mastered D7–N3 lesson.
Record completion with the lesson progress write after its exact corrections.
On upgrade, schedule already completed schema 14 lessons for the next local
day, preserving the original bytes first. Old progress has no completion
timestamp. A paused lesson keeps version 1 activities and scoring for its
entire unit. New enrollments in the three mastery units use version 2.

Existing review snapshots resolve through the version 1 on-demand bank,
including its original order and seeding. The new spaced scope uses a
reserved question per eligible lesson and freezes the enrolled objectives.
After Done, mark the reviewed lessons complete and clear the snapshot in
the same atomic save. A clock change cannot invalidate a frozen review.

## Schema 16 · Completion cases and missed-topic practice

The earlier course units and their completion continue to use the existing
saved results. Schema 16 adds two new unit IDs and a review scope. Only completed
case results from these units carry a stable list of topics missed on first
attempts. That list feeds a separate review scope with two reserve hands for
each topic. Earlier cumulative and next-day snapshots keep their existing
sequence and grading. Migration copies the original schema 15 bytes and
introduces no case completion or review marks.

## Schema 17 · Free Play showdown quest

The optional `freePlayQuest` belongs to the open Free Play table. It records
the number of correct recognitions, capped at two, and the answer or skip for
the current settled hand. The next deal clears that hand response in the same
save as the new table. Ending the table clears the quest. The session meter
uses the existing hand number and settlement, so it adds no saved counter.

The schema 16 bytes are copied before migration. The existing course results,
drafts, scheduled reviews, and table snapshot retain their values. Files
carrying the quest under an earlier schema are rejected.

## Schema 18 · Card-pick drafts

The optional `unitACardDraft` and `courseReviewCardDraft` save the selected
cards for the current activity before and after Check. Each entry names
its activity and contains unique cards from that activity. A checked pick
must match the saved score. Reopening a wrong reveal marks the original
cards. If the learner practices the correction, its picks and feedback
resume separately from the original score. Advancing or completing the
review clears the corresponding entry.

Migration copies the original schema 17 bytes. Earlier multiple-choice
selections and reveals keep their original multiple-choice UI until the
learner advances. New ownership questions use card picks.

## Schema 19 · Quick Game knockouts

New Quick Games store table rules version 2. Busted seats stay out, while
rules version 1 retains refill play and replay. On a terminal settlement, the
current table and completed archive are saved in the same transaction. A
schema 18 file is backed up byte-for-byte before the upgrade. The upgrade
closes a legacy terminal game's archive when its saved hands validate,
including a single terminal snapshot from an older game with a cap above 100.
Earlier schemas refuse knockout tables, archives and hand observations.

## Schema 20 · Review history and replay return

Reviews used to delete their answers on Done, so Progress could not show review
evidence. `reviewHistory` keeps each graded review answer (day, source, skill,
first try or correction, exact or not), written in the same commit as the answer
and capped at the newest 400. `replayReturn` stores the hand and coach page an
optional practice question left from, so Play can reopen that frame after a
relaunch. Reviews closed before the upgrade cannot be rebuilt; Progress labels
review counts as kept since the first saved day. A schema 19 file is backed up
byte-for-byte before the upgrade, and earlier schemas refuse both keys.

## Schema 21 · One-pair answers and replay questions

One-pair follow-ups append to the bounded review history in the same write as submission.
An upgrade recovers each grade still present in a follow-up snapshot, including a revealed
answer awaiting Done. The record omits the submission day when the old snapshot never
stored it. Existing dated records take priority at the cap. A one-pair restart folds the
finished set's independent, assisted and retry counts into `priorPairLessonAnswers`
before replacing it. Older attempts already overwritten have only their saved best
score. An optional replay now persists its own single-question scope. The loader
preserves the original bytes before upgrading and rejects these meanings in older files.

## Schema 22 · Hidden table styles

A Quick Game dealt by Quick start hides each computer's style until the learner taps its
seat (D75). `PracticeTableState` gains two optional keys: `stylesStartHidden` and
`revealedStyleSeats`. An older file has neither, which reads as a table whose styles are
shown, so saved games and custom tables look as before. Both keys are omitted unless a
game starts hidden. The archive copies a revealed seat into the active session snapshot so
the saved table and its archived hand stay equal. The loader preserves the original bytes
before upgrading and rejects the keys in older files.

## Schema 23 · Daily hand days

Today's hand (D78) is one call-or-fold spot dealt from the date. `ProgressState` gains one
optional key, `dailyHandDays`: the days whose hand was answered, ascending, at most 60.
It stores the day only. The answer is not graded into skills, mastery or spaced review.
An older file has no key, which reads as no solved day. The loader preserves the original
bytes before upgrading and rejects the key in files older than 23, and in a list that is
over 60, repeated or out of order.

## Schema 24 · Revised lesson questions

Three lesson catalogues were rewritten so that a scored question asks for the lesson's own
outcome: Unit A's endings, the first chip lesson, and the two journey units. No key was
added. `contentVersion` 2 now also means the revised catalogue in `unitA` and in the
`chips`, `readHands` and `decideHands` entries of `tableCourse`. A saved draft keeps the
catalogue it was started with, so its answers and retries still refer to the same questions,
and the next lesson moves to version 2. The loader preserves the original bytes before
upgrading and rejects version 2 of these units in older files.
