#!/usr/bin/env bash
# Gate: runs the checks PR CI runs (.github/workflows/ci.yml jobs unit, focused-ui, release).
# Usage: scripts/check.sh [--fast] [--part unit|focused-ui|release]
#   --fast   simulator-free checks only (screenshot tool tests, Drills package tests)
#   --part   only the checks of that CI job; no args runs every part
# Locally, simulator parts need GATE_SIMULATOR_UDID (a dedicated "Audit ..." simulator).
set -euo pipefail
cd "$(dirname "$0")/.."

fast=0
part=""
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) fast=1 ;;
    --part) part="${2:-}"; [ -n "$part" ] || { echo "--part needs a name" >&2; exit 2; }; shift ;;
    *) echo "usage: scripts/check.sh [--fast] [--part unit|focused-ui|release]" >&2; exit 2 ;;
  esac
  shift
done
case "$part" in ""|unit|focused-ui|release) ;; *) echo "unknown part: $part" >&2; exit 2 ;; esac

trap 'rc=$?; [ "$rc" -eq 0 ] || echo "GATE: FAIL"' EXIT

in_ci() { [ "${CI:-}" = "true" ] || [ "${GITHUB_ACTIONS:-}" = "true" ]; }

need_local_simulator() {
  if [ -z "${GATE_SIMULATOR_UDID:-}" ]; then
    echo "Locally this part needs GATE_SIMULATOR_UDID. Create a dedicated \"Audit ...\" simulator and pass its UDID; never use your own simulators." >&2
    exit 1
  fi
}

# Any iPhone simulator (CI selection logic) or the local dedicated one.
first_iphone() {
  if in_ci; then
    xcrun simctl list devices available -j | python3 -c 'import json, sys; print(next(d["udid"] for devices in json.load(sys.stdin)["devices"].values() for d in devices if d["name"].startswith("iPhone")))'
  else
    need_local_simulator
    echo "$GATE_SIMULATOR_UDID"
  fi
}

run_fast_checks() {
  python3 -m unittest discover -s tools/tests
  swift test --package-path GlassTableDrills
}

part_unit() {
  run_fast_checks
  # Testing builds the app as well; a separate Debug build repeats that work.
  test_simulator=$(first_iphone)
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTable \
    -destination "platform=iOS Simulator,id=$test_simulator" \
    -only-testing:GlassTableTests CODE_SIGNING_ALLOWED=NO test > "$logs/app-tests.log" 2>&1 || { cat "$logs/app-tests.log"; exit 1; }
  tail -30 "$logs/app-tests.log"
}

# The focused UI flows in two halves of equal length (737 s each in full UI run 50117616267),
# so that CI can run them side by side. FOCUSED_UI_HALF picks half 1 or 2; unset runs both.
focused_ui_half_1=(
  ReviewTeachingFollowupTests
  GradedTableRecoveryFlowTests
  FreeTableBackFlowTests/testAXENMathRulesReachable
  UnitAFlowTests/testPrivateCardsResumeAndRetrySameDeal
  FreePlayQuestFlowTests/testKoreanReduceMotionAnswerRepeatTapAndReopen
  NavigationChromeTests/testEnglishLightNavigationControls
  BeginnerReleaseTests/testLegacyTerminologyPreferencesUseOneLearningPolicy
  FreeRaiseFlowTests/testOneChipTapHoldLimitsCancelAndOddCommit
  FreeRaiseFlowTests/testDraggingAwayAfterRepeatStopsAndLowerLimitHolds
)
focused_ui_half_2=(
  LearningReferenceFlowTests
  NavigationChromeTests/testKoreanDarkAXNavigationControls
  TerminologyLearningFlowTests/testKoreanAXComparisonKeepsBothSeatIdentitiesAfterRestore
  FreeRaiseFlowTests/testRaiseAXPanFromAdjustmentCancelsStepAndScrolls
  FreeRaiseFlowTests/testBackgroundAndReopeningDoNotReviveReleasedRepeat
  GradedLearningFlowTests/testAXPostflopChartIsExplicitlyAStartingHandReference
  FreeDockFlowTests/testFixedSlotsCancelPressAndPreserveHeightThroughRaiseAndFold
  LearningFlowTests/testLessonTitleAlignsWithCloseAndClearsTheProgressStrip
)

part_focused_ui() {
  local tests
  case "${FOCUSED_UI_HALF:-}" in
    "") tests=("${focused_ui_half_1[@]}" "${focused_ui_half_2[@]}") ;;
    1) tests=("${focused_ui_half_1[@]}") ;;
    2) tests=("${focused_ui_half_2[@]}") ;;
    *) echo "FOCUSED_UI_HALF must be 1 or 2, not '$FOCUSED_UI_HALF'" >&2; exit 2 ;;
  esac
  if in_ci; then
    TEST_DEVICE="${TEST_DEVICE:-iPhone 17}"
    TEST_RUNTIME="${TEST_RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-26-2}"
    export TEST_DEVICE TEST_RUNTIME
    test_simulator=$(xcrun simctl list devices available -j | python3 -c '
import json, os, sys
devices = json.load(sys.stdin)["devices"].get(os.environ["TEST_RUNTIME"], [])
print(next((d["udid"] for d in devices if d["name"] == os.environ["TEST_DEVICE"]), ""))')
    if [ -z "$test_simulator" ]; then
      echo "::error::No available '$TEST_DEVICE' simulator on $TEST_RUNTIME. Installed:"
      xcrun simctl list devices available
      exit 1
    fi
    echo "Testing on $TEST_DEVICE ($TEST_RUNTIME) $test_simulator"
  else
    need_local_simulator
    test_simulator="$GATE_SIMULATOR_UDID"
  fi
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTable \
    -destination "platform=iOS Simulator,id=$test_simulator" \
    "${tests[@]/#/-only-testing:GlassTableUITests/}" \
    -resultBundlePath "$logs/focused-ui.xcresult" \
    CODE_SIGNING_ALLOWED=NO test > "$logs/focused-ui.log" 2>&1 || { tail -100 "$logs/focused-ui.log"; exit 1; }
  tail -30 "$logs/focused-ui.log"
}

part_release() {
  test_simulator=$(first_iphone)
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTableReleaseSmoke \
    -configuration Release -destination "platform=iOS Simulator,id=$test_simulator" \
    -derivedDataPath .build/ci-release-smoke -only-testing:GlassTableUITests/ReleaseSmokeTests \
    ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO test > "$logs/release-smoke.log" 2>&1 || { tail -100 "$logs/release-smoke.log"; exit 1; }
  tail -30 "$logs/release-smoke.log"
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTable \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath .build/ci-release CODE_SIGNING_ALLOWED=NO build > "$logs/release-build.log" 2>&1 || { tail -100 "$logs/release-build.log"; exit 1; }
  python3 tools/verify_release.py .build/ci-release/Build/Products/Release-iphoneos/GlassTable.app
}

logs=.
if ! in_ci && [ "$fast" -eq 0 ]; then
  need_local_simulator
  mkdir -p .build/gates
  logs=$(mktemp -d .build/gates/run.XXXXXX)
  echo "Gate logs: $logs"
  xcodegen generate
fi

if [ "$fast" -eq 1 ]; then
  run_fast_checks
else
  case "$part" in
    unit) part_unit ;;
    focused-ui) part_focused_ui ;;
    release) part_release ;;
    "") part_unit; part_focused_ui; part_release ;;
  esac
fi

echo "GATE: PASS"
