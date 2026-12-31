# CI and TestFlight

Every job that starts a simulator uses `macos-26` with Xcode 26.6, the default in
`.github/actions/prepare`, except `ios-18`, which needs `macos-15` and Xcode 26.3. The CI
device build and the TestFlight upload use the `xcode-27` runner with Xcode 27.2. Update
those two pins together to keep CI's release build on the shipping toolchain. The TestFlight
job checks the archive for iOS SDK 27 or later before upload.

No simulator starts on the `xcode-27` runner, because one release job in four failed there
(D87). So CI opens the app on iOS 26, and one job of the full UI suite on iOS 18: `macos-15` is
the only image with an older system. That job also builds the project with an older Xcode 26,
whose compiler gives up on long arithmetic in a view that 26.6 still accepts.
[Shipping a build](#shipping-a-build) has the steps for iOS 17 and iOS 27.

| Workflow | Runs on | What it checks | Time |
| --- | --- | --- | --- |
| `ci.yml` | pushes to `main`, pull requests, by hand | three parallel jobs: `unit` (tool tests, Drills tests, app build + unit tests, Release launch smoke test), `focused-ui` (focused teaching, recovery, table and control flows, shared by two `focused-ui-half` runners), `release` (device Release build checked by `tools/verify_release.py`) | 22 to 29 min with four free runners |
| `engine-gate.yml` | Engine changes, Sundays, by hand | `swift test -c release` for GlassTableEngine | about 5 min |
| `ui-tests.yml` | nightly on `main` (due 03:23 KST, often hours late) when `main` has a commit without a finished run, pull requests that edit it, by hand; a newer push cancels an older branch run | the full UI flow suite, split across five balanced shards, and the focused flows of `ci.yml` on an iPhone 16 with iOS 18 (`ios-18`); in a shard a failed test is retried once only if `.github/flaky-tests.txt` lists it with an open `flaky-test` issue (D63) or if the simulator lost one of its touches | 84 to 89 min for each shard since they were balanced again on 2026-12-28, 86 to 100 in the run before; 29 min for `ios-18`. The suite ends with its last shard, which may have to wait for a runner: about 95 min alone, 111 to 153 beside CI |
| `release.yml` | a pushed `v*` tag | requires a CI run that tested the tagged commit, a passing UI suite on it and a green engine gate, then archives, signs and uploads to TestFlight | 8 to 10 min |

Dependabot proposes action updates once a month. Actions are pinned by commit, with the
version in a comment, so a moved tag cannot change what a release run executes.

## The gate before a merge

`ci.yml` has to pass before merging. Its jobs always run and report, so the required checks
never go missing; when only `docs/`, Markdown files or issue templates changed, each job's
`changes` step (`.github/actions/changes`) skips the build and tests (D60). The required
`focused-ui` job runs no tests itself: it passes only when both halves passed (D83).
`scripts/check.sh` lists which flows each half runs, and `FOCUSED_UI_HALF=1` or `2` runs one
of them.

Every job gets a new machine, and the first start of its simulator takes minutes. So a part
builds, starts the simulator, waits until it has opened an app, and then tests. A stalled
simulator is started again, once. It does not start beside the build, because that was slower
(D87). The Release smoke test follows the unit tests in their job, so its simulator is already
running. A failed job uploads its logs and then its result bundle, as two artifacts with `-logs`
and `-result` in their names; `release` runs no tests and uploads only its logs. Every gate
step stops about 15 minutes before its job would, because a job killed at its own limit
uploads nothing.

## The full UI suite

It runs nightly on `main` and by hand, not on every merge (D62). The nightly run skips a
commit that already passed and fails fast, on Linux, on one that already failed. A newer
commit cancels an older run on a feature or release branch, never on `main` or a tag.

GitHub starts scheduled runs late when it is busy, most of all on the full hour. Over the 60
nightly runs to 2026-12-27 the suite started 1.5 to 21 hours late, 5.5 in the median, and the
engine gate about 3. Both schedules left the full hour on 2026-12-28. Do not plan a release
around the nightly run: start the suite by hand.

A failed test is run a second time only if `.github/flaky-tests.txt` lists it with an open
`flaky-test` issue (D63), or if the test machine failed during it
(`tools/ci_machine_faults.py`): the simulator's own log shows that it lost a touch, or the
test's first error is that Xcode missed the start of the app. Any other failure fails the
shard on its first attempt.
The retry uses `test-without-building` in a fresh runner process; a test that passes then is
named in a `Flaky, passed on retry` warning instead of failing the run. The list is checked
against open issues before the shards start, so a closed issue still on the list fails the
run. Xcode’s automatic retry re-ran every class in the shard in run 41166542595, doubling
the run to 2h8m. Review screenshots attach only with `TEST_RUNNER_GT_CAPTURE_EVIDENCE=1`,
which also runs four dark-mode twins of layout tests in `BilingualConsistencyB20Tests`. They
measure what their light twins measure, so CI skips them.

The five shards are balanced by the class minutes of run 52374465904 (2026-12-28). A new UI
test class runs without editing the workflow: it is estimated from its test count and flagged
with a warning. When a run has measured it, print the table again and paste it into the
workflow:

```sh
gh run download <run-id> --pattern 'ui-observer-shard-*' --dir /tmp/ui-run
python3 tools/ui_shard_minutes.py /tmp/ui-run
```

The shard step fails if any `XCTestCase` class in `GlassTable/UITests` is not assigned to a
shard.

Each shard starts its simulator before it builds. A new simulator is busy with itself for about
three minutes, and most of that then passes during the build and not during the first tests.

The account has five macOS runners, `ci.yml` needs four and the suite six. So on a branch:
cancel a suite run that is still going, push, wait until the four CI jobs are running, then
start the suite. A suite that is queued first takes all five and CI waits behind it.

To run the suite on a branch before merging: Actions → UI tests → Run workflow → pick the
branch. A pull request that edits `ui-tests.yml` runs the whole suite on every push, so keep
workflow edits in a pull request of their own.

### Reading a failure

1. Open the failed shard's `ui-tests-shard-N` artifact, or the CI job's `-result` artifact.
   Artifacts are kept for 14 days.
   The result bundle holds the screen and its element tree at the moment of the failure.
2. Run that test alone on a dedicated Audit simulator with `-test-iterations 3`.
3. Fix the cause. A test that needs a sheet, an animation or a count must wait for it, not
   for a fixed number of seconds: on a slow runner the first-use table guide rose after a
   two-second wait and covered the next button (`FreePlayQuestFlowTests`, run 52012382642).
   A tap belongs well inside the screen: one two points from the edge arrived and did not
   close a menu (`NavigationChromeTests`, run 52394922203).

When the screen alone does not explain it, the bundle also holds a recording and the
simulator's system log:

- `xcrun xcresulttool export attachments --path X.xcresult --output-path OUT` gives the
  recording. A still screen adds no frames, so pick frames by their own times
  (`ffprobe -show_entries frame=pts_time`), not by seeking to a second.
- `xcrun xcresulttool export diagnostics --path X.xcresult --output-path OUT` gives
  `system.logarchive`. `/usr/bin/log show --archive OUT/…/system.logarchive --debug
  --predicate 'process == "GlassTable"'` lists every touch under
  `com.apple.UIKit:EventDispatch`, which shows whether a tap was delivered, and whether it was
  cancelled. Write the full path: `log` alone is a different command in zsh. The lines carry
  UTC times, while `--start` and `--end` take the Mac's.
- A tap that did nothing can be the simulator's fault. In the same archive, look at
  `--predicate 'process == "backboardd" AND eventMessage CONTAINS "canceling paths"'`. A line
  whose contact is still `touching` means that the simulator lost the end of the tap. The app got
  a cancelled touch and rightly did nothing. That was one touch of 773 in run 52699093153, and in
  run 52749192294 one of 780 in one shard and one of 988 in another. The shards now look for that
  line themselves and run such a test once more. The jobs `ios-18` and `focused-ui-half` do not:
  re-run them with `gh run rerun --job <job-id>`.
- So can a wait that ran out although the element was there. `xcrun xcresulttool get
  test-results activities --path X.xcresult --test-id 'Class/test()'` times every step. In that
  same run a lookup that takes 0.1 seconds took five, because the simulator stood still for ten
  seconds. A wait whose condition looks up many elements needs time for that: 40 seconds cost
  a passing test nothing.
- So can a tap right after the app was opened again. In run 52743029990 the Home button acted
  ten seconds late, so the app left the screen after the test had reopened it. `leaveAndReturn`
  in the UI tests waits for each step. The recording's clock lagged there; the `SpringBoard`
  lines of the archive gave the true order.
- So can a test that never got its app. `Timed out while launching application via Xcode` means
  that Xcode gave up after a minute, and `Failed to get launch progress` that it never heard of
  the start. In run 52970598633 the next test started the same app ten seconds later. In run
  52897457918 the app was up and idle while Xcode waited twenty minutes for it. Both happened to
  the first tests of a shard. The shards run such a test once more too.
- One failure has no known cause. In run 52970598633 a two-second hold on "+" did nothing
  (`FreeRaiseFlowTests`, iOS 18.6): the app had the touch 0.02 seconds after it landed, but the
  recording shows the button pressed only 2.4 seconds later, after the finger had begun to move.
  None of the app's own recognizers takes that touch. The five runs before it and the repeat
  passed. A test holds its finger perfectly still, which no hand does.

When a CI job's gate step ran into its limit, the `-logs` artifact shows how far it got.
Without a `simulator-boot.log` it hung before or in the build. If that file does not end in
`opened an app`, it hung in the simulator's start, and otherwise in the tests. For the step
`Gate (release smoke)` that file is there from the unit tests, so read `release-smoke.log`
first: without `TEST BUILD SUCCEEDED` it hung in the build.

A test that `exceeded execution time allowance` and then `Failed to terminate` the app points at
the simulator. In run 52408638210 the test before it had passed, and collecting diagnostics from
the same simulator timed out as well.

A log that ends in `The test runner hung before establishing connection` ran no test: the
runner's simulator never answered (run 52358692834). Re-run such a job alone with
`gh run rerun --job <job-id>`, which GitHub accepts once the whole run has ended. `gh run view
<run-id> --json jobs --jq '.jobs[] | {name, databaseId}'` lists the ids; the number in the
browser's address is a different one.

`Timed out while launching application via Xcode` can be the runner's fault as well. The
artifact `ui-observer-shard-<n>` keeps a sample of the app while a launch is pending. In run
52897457918 the first test of a shard ended that way, and the second waited 20 minutes for an
app whose main thread was idle in its run loop: it had started, and Xcode had missed it. The
other 105 tests passed. Re-run that job alone too.

`Unable to find a device matching the provided destination specifier` after `opened an app`
ended two jobs on the `xcode-27` runner, where xcodebuild listed no simulator for up to eleven
minutes (runs 52404784290 and 52408638210). If it ever appears on `macos-26`, suspect
`build_and_test` in `scripts/check.sh` first: it starts the simulator ahead of the tests.

## One-time setup for TestFlight

You do these steps once, in a browser. Nothing here goes in the repository.

1. **Apple Developer Program.** TestFlight needs the paid membership (US$99 a year):
   <https://developer.apple.com/programs/enroll/>. A free personal team can install on
   your own phone, but it cannot upload builds.
2. **Team ID.** Go to <https://developer.apple.com/account> → Membership details →
   copy **Team ID** (10 characters).
3. **App record.** In <https://appstoreconnect.apple.com> → Apps → **+** → New App:
   - Platform iOS, name Glass Table, primary language Korean.
   - Bundle ID `com.michaelju.glasstable`. If it is not in the list, register it first
     at Certificates, IDs & Profiles → Identifiers → **+** → App IDs.
   - SKU: any text, for example `glasstable`.
4. **API key.** In App Store Connect → Users and Access → Integrations → App Store
   Connect API → Team Keys → **+**:
   - Name `GitHub TestFlight`, access **Admin**. Automatic signing creates certificates
     in the cloud, and that needs Admin. Whether App Manager is enough is unconfirmed.
   - Download the `.p8` file. Apple lets you download it **once**.
   - Copy the **Key ID** from the key's row and the **Issuer ID** shown above the list.
5. **GitHub secrets.** On a Mac, in the folder holding the downloaded key:

   ```sh
   gh secret set APPLE_TEAM_ID --repo mhju0/glass-table      # paste the Team ID
   gh secret set ASC_KEY_ID --repo mhju0/glass-table         # paste the Key ID
   gh secret set ASC_ISSUER_ID --repo mhju0/glass-table      # paste the Issuer ID
   base64 -i AuthKey_XXXXXXXXXX.p8 | gh secret set ASC_KEY_P8 --repo mhju0/glass-table
   ```

   Replace `AuthKey_XXXXXXXXXX.p8` with the real file name. Then keep the `.p8` file
   in a password manager and delete the loose copy. Never commit it.

## Shipping a build

Use the focused checks and evidence template in [validation.md](validation.md) first.
Keep one frozen candidate for the checks; record any unresolved failures explicitly.

1. Raise `CFBundleVersion` in `project.yml` (TestFlight refuses a build number it has
   seen). Change `CFBundleShortVersionString` only for a new public version.
2. Open the pull request and wait for CI. Then run the full UI suite once on the branch
   head and wait (about 90 min when no other macOS job runs):
   `gh workflow run ui-tests.yml --ref <branch>`.
3. Test on the two systems that no runner has: the focused UI flows with iOS 17, the oldest
   one the app supports, on an iPhone SE and on an iPhone 15, and the Release build on iOS 27
   (D87). Screens end differently without a Home button, so a control can stand in a dead
   spot on one of the two phones only. Take the ids of three `Audit` simulators from
   `xcrun simctl list devices available`:

   ```sh
   # Once for each of the two iPhones with iOS 17.
   GATE_SIMULATOR_UDID='replace-with-an-iOS-17-Audit-UDID' ~/.agents/bin/heavy xcode -- \
     scripts/check.sh --part focused-ui
   GATE_SIMULATOR_UDID='replace-with-an-iOS-27-Audit-UDID' ~/.agents/bin/heavy xcode -- \
     scripts/check.sh --part release-smoke
   ```

4. Merge with a **merge commit**. A squash or rebase makes a new commit that has no UI run.
5. Tag the branch head you tested, now part of `main`, as `v<version>-<build>` and push the
   tag:

   ```sh
   git fetch origin
   git tag v1.2-47 <tested-sha>
   git push origin v1.2-47
   ```

   Tagging `main` itself also works once the nightly run, or one started by hand, has passed
   on that commit.

6. Watch Actions → TestFlight and record its run link. Then check the build's
   processing status and tester availability in App Store Connect → TestFlight.
   Record the installed build and an actual phone flow separately from upload success.

The workflow refuses to upload when:

- a secret is missing;
- the tag is not on `main`;
- no CI run tested the tagged commit. A documentation push passes CI with every gate skipped
  and does not count; run CI by hand on the tag;
- the UI suite did not pass on it;
- the newest engine gate is not green, on that commit or else on `main`;
- the tag does not equal `v` + version + `-` + build from `project.yml`;
- `tools/verify_release.py` rejects the archived app.

Once a missing check has passed, re-run the TestFlight run.

A refused tag can be deleted and pushed again:
`git push origin :refs/tags/v1.2-47`.

## Evidence boundaries

The release workflow has uploaded TestFlight builds 31–38, 1.1 (43) and 1.2 (44) to (47). Runs
and evidence for each build are in [build-history.md](build-history.md) and the release records
under [records/](records/README.md). A successful upload is not an App Store submission or
proof of processing, installation or correct phone behavior. Keep those states in
the build record. If signing fails, the archive and export logs are kept as a
workflow artifact named `testflight-logs`.

See [local development and evidence reuse](development.md) for staged commands and timing references.
