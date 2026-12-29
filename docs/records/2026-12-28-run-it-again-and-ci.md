# 1.2 (44) release and CI check

- **Date:** 2026-12-28 · **Kind:** report
- **Originals:** none kept. Runs are on GitHub Actions; screenshots were local.
- **Asked by / for:** the owner, who asked for a better app as a TestFlight build and for the
  repository's test runs, failures and routines to be checked and updated to match it.

## What it was

Version 1.2 (44) adds *Run it again*, tells a finished hand on the table and puts the
learner's felt behind card questions and hand reviews (D84–D86). The second half checked
every workflow, its recent failures and its timing, and changed what no longer fitted.

## Findings and decisions

- **The first attempt of nightly run 52012382642 failed on a race in the test, not in the app.**
  `FreePlayQuestFlowTests` treated the first-use table guide as optional and waited two
  seconds for it. On a slow runner it rose later and covered the menu. The test now waits for
  the guide, closes it and checks that it is gone (`010e730`).
- **The runners' compiler is stricter than the Mac's.** Run 52316981345 failed in every job
  that builds with Xcode 26.6, which gave up on a chain of overlays in `PlayingCardView` that
  Xcode 27.3 type-checks at once. Splitting the expression fixed it (`bb9ff2d`). A local pass
  does not prove that the runners can compile a new view.
- **The release job had too little room.** On a slow runner its smoke test took 25 minutes
  instead of 12 to 20, and the 30-minute limit cut the device build off in run 52318961596.
  Nothing was wrong with the code. The gate step got 50 minutes. Since the smoke test left this
  job (below), 20 are enough.
- **Three release jobs hung and left no log**, two on 2026-12-17 and one in try-out run
  52390274996. A job killed at its own limit uploads nothing. The third one's gate step had a
  limit five minutes below the job's, and that was too tight: the step ended two and a half
  minutes late, and the upload was cut off after about as long. The margin is now about 15
  minutes, the logs go up before the much larger result bundle, and a hung test is stopped
  after 15 minutes and named. The new restart had a gap of its own: it shut the stalled
  simulator down without a time limit. The shutdown now gets a minute.
- **The next hang left its log, and it was a measurement.** In run 52408638210 the smoke test
  passed in 26 seconds. The launch measurement after it asked the simulator to close the app,
  and that never happened. The test was stopped after 15 minutes, ending it took 11 more, and
  collecting diagnostics from the same simulator gave up after another ten. The measurement has
  no stored baseline, so it could not fail on a slow launch. On that runner a launch took 7.7
  seconds in a healthy run. It left the gate and stays in the full UI suite.
- **A tap at the edge of the screen did not close a menu.** CI on `main` (run 52394922203)
  failed in `NavigationChromeTests` on a tree that had passed two hours earlier. The
  simulator's log shows the finger go down and up inside the app, 78 milliseconds apart and two
  points from the left edge, and the menu stayed open. `AccessibilityFlowTests` closes the same
  menu with a short press on the table below it. Both tests now share that press.
- **`release.yml` asked for a UI run but never for CI.** It now requires a CI run that tested
  the tagged commit, a passing UI suite on it and a green engine gate. A pass alone proves
  nothing: run 52011522900 passed on a documentation push with all four gates skipped.
- **None of the last 60 nightly runs started at 03:00 KST.** GitHub started them 1.5 to 21
  hours late, 5.5 in the median, and the weekly engine gate about 3 hours late over 23 runs.
  GitHub names the full hour as its busiest time, so both now start at another minute.
  Whether that helps shows only after a week of runs.
- **Signing secrets were visible to every step of the release job**, including tools it
  installs. Each step now gets only the ones it uses. Actions are pinned by commit.
- **A simulator that has just started can fail a run by itself.** It did so in three runs on
  this day, each time without a fault in the app. In run 52358692834 it never answered, and
  the release check used 37 minutes without running a test. In runs 52368449071 and
  52374299954 the first app launch was given up or lost. The job of 52374299954 passed when it
  ran again. The gate now waits until the simulator has opened an app before it tests, and
  restarts a stalled one once.
- **That new start made the `release` check worse, and the runner got the blame first.** In the
  two runs with it all six jobs on `macos-26` passed. The `release` job on the `xcode-27` runner
  failed three times out of three, and once before in the try-out with the parallel start. In
  runs 52404784290 and 52408638210 (second attempt) xcodebuild did not find the simulator that
  had just opened an app. A longer search, five minutes instead of about one, did not help: it
  listed no simulator for eleven, and the machine then needed nine minutes to upload 28 KB. A
  small machine kept busy by a simulator that has just started would explain that; it is not
  proven. The runner was already weak: with the old order 29 of its 39 jobs since 2026-12-01
  passed. In seven the simulator lost the first launch or never answered, two hung without a
  log and one ran out of time. On `macos-26`, where the check ran until 2026-12-04, 61 of 64
  passed. The smoke test now runs at the end of the `unit` job, and `xcode-27` only builds for
  a device and checks the bundle. The TestFlight workflow does nearly the same there without
  trouble.
- **Starting the simulator beside the build made the gate slower.** It looked like an easy
  saving. In try-out run 52390274996 everything except the tests took 431 and 454 seconds in
  the two focused halves, against 345 and 412 before, and 13 of the 65 tool tests failed, ten
  of them on their own eight-second limit. The gate builds first and starts the simulator
  after that.
- **The tests of the UI observer had limits that only a quiet machine meets.** Each event got
  four seconds and each run eight. One test failed on a busy Mac, and with six copies side by
  side at background priority 7 to 9 of the 27 failed in every copy. An event now gets a
  minute, four tests no longer have to win a race, and a failure prints the log of its run.
  The longer limits first let five tests miss faults they used to catch, two of them because a
  helper ended by itself after a minute. Fourteen faults put into the observer on purpose now
  each fail a test.
- **One shard spent more than a quarter of its time measuring the same thing twice.**
  `BilingualConsistencyB20Tests` fills a shard alone (87 of 412 test minutes in run
  52320449947). Four of its tests repeat a light-mode test in dark mode, 24 minutes there and
  27 in run 52374465904, and CI keeps no screenshots of them. In two saved full runs all 56
  and 55 measured heights and button frames were the same in both appearances: the app reads
  the appearance only for colours and the width of a card's outline. They now run only when
  screenshots are asked for.
- **CI and a full UI run need nine macOS runners, and five are available.** A suite run that
  starts first holds all five, and CI waits behind it. Push, wait until the four CI jobs run,
  then start the suite; it was 15 to 60 minutes slower beside CI than alone.

Timings measured on this release:

| | Before | After |
| --- | --- | --- |
| All full-suite tests | 421 min | 394 min without the four dark twins |
| Longest of the five shards, tests only | 93 min | 79 min by the new table |
| The five shard jobs | 86 to 100 min (run 52374465904) | 84 to 89 min (run 52408638214) |
| Full suite, first shard's start to the last one's end | 95 min alone, 111 to 135 beside CI | 153 min beside CI: one shard waited 73 for a runner that a hung `release` job held |
| CI with four free runners | 22 to 27 min | about the same: its longest job, a focused half, took 21 and 22 min (run 52408638210) |

Considered and left alone: accepting a UI run on an identical tree (a different commit is
not the tested one), adding one-off failures to the retry list (none has an issue or a
second occurrence), and a third focused UI runner (it would wait for a free slot).

## Outcome

- PR #138 (the app), PR #139 (gate, release check, UI suite, documents and two fixes for the
  largest text sizes), tag `v1.2-44` on `9634fcf`, upload run 52394920677.

## Still open

- CI no longer opens the app on iOS 27 or launches a build of the shipping compiler. The
  `release` job was the only one that did, and it never found a fault in the app that way. A run
  on an iOS 27 simulator is now a step before a tag. The smoke test can move back once a runner
  with iOS 27 proves dependable.
- The three release jobs that hung without a log stay unexplained.
- `AccessibilityFlowTests/testCountKeypadCanOpenAndCollapseAtAccessibilityXXXL` once ended in
  the same Xcode launch timeout as run 52368449071. The full suite does not wait for a first
  app launch, as the gate now does. Add that if it happens again.
- `PairLessonFlowTests/testExactResumeAndSeparateIndependentAndCorrectionScores` failed once
  without a confirmed cause. A second time is the moment to open a `flaky-test` issue.
- The owner may choose to skip CI on `main` for a tree that already passed as a pull request,
  and the nightly run for commits that change only CI. Both save runner time and both weaken a
  check, so neither was changed.
- Old remote branches `release/inspect-glass-table-41`, `release/inspect-glass-table-builds`,
  `release/internal-testflight-40`, `-41`, `-42` and `release/public-1.1-43` are still there.
