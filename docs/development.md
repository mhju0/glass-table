# Local development and verification

Run from the checkout root. Use a dedicated, available Audit iPhone and keep its UDID
for the session. Check the Xcode queue before starting. Never change another job's slots.

```bash
~/.agents/bin/heavy status
xcrun simctl list devices available | grep Audit
export GATE_SIMULATOR_UDID='replace-with-the-dedicated-Audit-UDID'
```

## Choose the smallest useful check

1. Tooling and scripts. Run the Python suite. The fast gate runs its files side by side.
2. Engine. Use Release, even for a single test filter. Retain the complete release gate.
3. Drills and grading. Start with a specific suite. Follow with the fast gate.
4. Persistence. Include golden fixtures and measure large histories separately.
5. Screens and layout. Batch screen flags on one device, then reuse the generic
   simulator product for a second device. Check both sizes and every variant.
6. Interaction and accessibility. Exercise scrolling and state restoration.
   Add `-test-iterations 3` for formerly unstable cases and inspect each attempt.
7. Release tooling. Run the unsigned smoke and bundle checks. No upload is involved.
8. Integration and CI. Freeze a clean candidate, run the full local checks, review
   it, then reconcile PR and merged-main jobs independently.

```bash
python3 -m unittest discover -s tools/tests
~/.agents/bin/heavy xcode -- swift test -c release --package-path GlassTableEngine
~/.agents/bin/heavy xcode -- swift test --package-path GlassTableDrills --filter ProgressionGoldenFileTests
~/.agents/bin/heavy xcode -- scripts/check.sh --fast
GT_MEASURE_SAVE=1 ~/.agents/bin/heavy xcode -- swift test -c release --package-path GlassTableDrills --filter SaveLatencyMeasurementTests
~/.agents/bin/heavy xcode -- tools/uisweep.sh --matrix --screen records-mixed
GT_SIM='Audit Glass Table Learning Home 13 mini' ~/.agents/bin/heavy xcode -- tools/uisweep.sh --matrix --no-build --screen records-mixed
~/.agents/bin/heavy xcode -- bash -ec '
  xcodegen generate
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTable \
    -destination "platform=iOS Simulator,id=$GATE_SIMULATOR_UDID" \
    -only-testing:GlassTableTests/PracticePeriodsTests \
    -only-testing:GlassTableUITests/NumericalRecordsFlowTests CODE_SIGNING_ALLOWED=NO test'
~/.agents/bin/heavy xcode -- scripts/check.sh --part release-smoke
~/.agents/bin/heavy xcode -- scripts/check.sh --part release
```

### Preparing a UI workflow change

When a PR changes `.github/workflows/ui-tests.yml`, every new revision of
that PR qualifies for all five shards, even if the latest commit only edits
a test. Stabilize the affected interactions and run the local gate before
pushing the workflow change. Batch related edits and check for an existing
run at the same head before dispatching manually. Keep automatic PR,
nightly and release checks intact.

The AX5 light and dark matrices exercise Next on the opening pair immediately
after capturing it. Verify the four `B20_AX_FLOW teach-pair-next` results
(English and Korean in each appearance) when comparing test inventories.
The former standalone test relaunched those four identical fixtures.

### Screenshot matrix

The matrix runs eight captures per screen by default. Each launch gets a new store
and a clean installation. Output is under the printed directory by language,
appearance and text size. A single variant still uses GT_LANGUAGE and GT_APPEARANCE.
The build targets generic iOS Simulator. Device type and runtime are resolved anew
for each disposable simulator. Rebuild after changing any external build settings.

## Candidate and merge

```bash
export EVIDENCE="$HOME/Workspace/Artifacts/glass-table/$(git rev-parse HEAD)-$(date +%s)"
~/.agents/bin/heavy xcode -- python3 tools/gate_evidence.py record "$EVIDENCE"
tail -10 "$EVIDENCE/gate.log"
git fetch --prune origin
codex review --base origin/main
gh pr checks --watch
gh run list --commit "$(git rev-parse HEAD)"
# After synchronizing merged main, keep the original EVIDENCE value.
~/.agents/bin/heavy xcode -- python3 tools/gate_evidence.py verify "$EVIDENCE"
```

Record runs release Engine tests and the complete scripts/check.sh in sequence.
Local logs and focused results use unique .build/gates directories. Keep the
trusted external log and manifest together. Compare only within the same session
and checkout with unchanged external settings. The two libraries are local tree
inputs. Any override, changed dependency source, simulator preference change,
missing evidence or mismatch requires a fresh run. A different commit with the
same inputs is equivalent-tree evidence. It cannot prove direct execution on main.

Check the head SHA and job conclusions for both CI and UI tests. A workflow edit
starts PR UI automatically. Dispatch ui-tests.yml once on the relevant ref if
no valid run exists. Inspect all five shards, including inventory and skip counts.
Plan with the times in `docs/ci-cd.md`. Start the full suite once CI has its four runners;
that page says why and in which order. Local queue time is separate. Shut down only devices
you started.

The runners build the unit and UI jobs with an older Xcode than most Macs. Its type
checker gives up on long modifier chains with inline arithmetic that a newer Xcode
accepts ("unable to type-check this expression in reasonable time"). Split such a view
into named values and a helper, and let CI compile a new view before starting the suite.
