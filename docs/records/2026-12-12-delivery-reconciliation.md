# Glass Table delivery notes, December 12

The October save plan, November curriculum pilot and December design notes
describe different releases. The following records supersede their task lists.

- The approved save checks (steps 1, 2 and 4 of the October plan
  at commit `fcb0fdb`) covered the build 37 migration fixture, save latency and
  draft flushing. The measured one-year file was 1.5 MB and saved in 31 ms on
  the development Mac. Revisit performance with a real history over 5 MB.
  History compaction and a browser for automatic recovery copies were outside
  the approved work.
- The lesson research informed the curriculum. The review checkpoint proposal
  is implemented in CourseReview and exercised by CourseReviewTests,
  CourseReviewContentTests and CourseReviewFlowTests. The pilot's release
  sequence is historical. Distribution requires a separate release decision.
- The design and lesson changes merged in #130, #131 and #132. Decisions
  D70–D81 describe the scope. DailyHandTests, TableFeltTests and the lesson
  journey tests cover the corresponding rules. Prototype scores and earlier
  device checks do not establish the current build's readiness.
- The November 10 comparator research concerned a previous store review.
  No app change was requested in that record.

Untracked originals remain in the owner's private December 12 reconciliation
archive. The tracked save plan is available with
`git show fcb0fdb:.scratch/save-integrity/plan.md`.
