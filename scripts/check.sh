#!/usr/bin/env bash
# Gate: runs the checks PR CI runs (.github/workflows/ci.yml jobs unit, focused-ui, release).
# Usage: scripts/check.sh [--fast] [--part unit|release-smoke|focused-ui|release]
#   --fast   simulator-free checks only (screenshot tool tests, Drills package tests)
#   --part   only that part; no args runs all four. CI runs release-smoke in its unit job
# Locally, simulator parts need GATE_SIMULATOR_UDID (a dedicated "Audit ..." simulator).
set -euo pipefail
cd "$(dirname "$0")/.."

fast=0
part=""
while [ $# -gt 0 ]; do
  case "$1" in
    --fast) fast=1 ;;
    --part) part="${2:-}"; [ -n "$part" ] || { echo "--part needs a name" >&2; exit 2; }; shift ;;
    *) echo "usage: scripts/check.sh [--fast] [--part unit|release-smoke|focused-ui|release]" >&2; exit 2 ;;
  esac
  shift
done
case "$part" in ""|unit|release-smoke|focused-ui|release) ;; *) echo "unknown part: $part" >&2; exit 2 ;; esac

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

# A runner's simulator starts cold. On 2026-12-28 two runs failed because its first app launch
# was lost, and a third waited 37 minutes and ran no test. So it counts as ready when it has
# opened an app, and one that has not after twelve minutes is started over, once. It does not
# start beside the build: the two slowed each other down and took longer together.
ready_simulator() {
  in_ci || return 0
  local try starting
  for try in 1 2; do
    {
      date -u '+%T starting'
      xcrun simctl bootstatus "$1" -bd || exit
      until xcrun simctl launch "$1" com.apple.Preferences; do sleep 5; done
      xcrun simctl terminate "$1" com.apple.Preferences || true
      date -u '+%T opened an app'
    } >> simulator-boot.log 2>&1 &
    starting=$!
    for _ in $(seq 144); do
      kill -0 "$starting" 2>/dev/null || break
      sleep 5
    done
    if ! kill -0 "$starting" 2>/dev/null && wait "$starting"; then
      cat simulator-boot.log
      return 0
    fi
    pkill -P "$starting" || true
    kill "$starting" 2>/dev/null || true
    # What holds up the start can hold up the shutdown as well, so it gets a minute.
    python3 -c 'import subprocess, sys; subprocess.run(sys.argv[1:], timeout=60)' \
      xcrun simctl shutdown "$1" || true
    [ "$try" -eq 2 ] || echo "::warning::The simulator did not start; trying once more."
  done
  cat simulator-boot.log
  echo "::error::The simulator did not start, so no test ran. Re-run this job."
  return 1
}

# A test that hangs is stopped after 15 minutes and named in the log. The longest one here took
# 7.2 minutes in CI, and a slow runner may double that. With a stuck simulator, ending the test
# and collecting its diagnostics took another 25 minutes (run 52408638210).
test_limits=(-test-timeouts-enabled YES -default-test-execution-time-allowance 900)

# Builds, waits for the simulator, then tests. $1 log, $2 simulator, then xcodebuild arguments.
# The result bundle lands beside the log.
build_and_test() {
  local log=$1 simulator=$2 arguments
  shift 2
  arguments=(-project GlassTable.xcodeproj -destination "platform=iOS Simulator,id=$simulator"
    CODE_SIGNING_ALLOWED=NO "$@")
  xcodebuild "${arguments[@]}" build-for-testing > "$log" 2>&1 || return 1
  ready_simulator "$simulator" || return 1
  xcodebuild "${arguments[@]}" -resultBundlePath "${log%.log}.xcresult" "${test_limits[@]}" \
    test-without-building >> "$log" 2>&1
}

run_fast_checks() {
  # Every build in CI starts from nothing, which takes two to three times as long optimized, so
  # little would be saved there. It keeps the plain debug build, and both kinds stay tested.
  if in_ci; then
    python3 -m unittest discover -s tools/tests
    swift test --package-path GlassTableDrills
    return
  fi
  # Locally this runs whenever an agent stops. The package tests play out thousands of deals:
  # 129 seconds as a plain debug build, 18 optimized. Assertions and DEBUG stay on.
  swift test --package-path GlassTableDrills --scratch-path GlassTableDrills/.build/optimized \
    -Xswiftc -O -Xswiftc -assert-config -Xswiftc Debug
  # One process for each file, because two of them mostly wait. They come after the Swift tests:
  # some measure fractions of a second, and a busy Mac has made them fail.
  printf '%s\n' tools/tests/test_*.py | xargs -n 1 -P 4 sh -c '
    output=$(python3 -m unittest discover -s tools/tests -p "${1##*/}" 2>&1); code=$?
    printf "%s\n%s\n" "$1" "$output"
    exit "$code"' _
}

part_unit() {
  run_fast_checks
  test_simulator=$(first_iphone)
  # Testing builds the app as well; a separate Debug build repeats that work.
  build_and_test "$logs/app-tests.log" "$test_simulator" -scheme GlassTable \
    -only-testing:GlassTableTests || { cat "$logs/app-tests.log"; exit 1; }
  tail -30 "$logs/app-tests.log"
}

# The focused UI flows in two halves, about 15 minutes of tests each on a runner, so that CI
# can run them side by side. FOCUSED_UI_HALF picks half 1 or 2; unset runs both.
focused_ui_half_1=(
  ReviewTeachingFollowupTests
  GradedTableRecoveryFlowTests
  FreeTableBackFlowTests/testAXENMathRulesReachable
  UnitAFlowTests/testPrivateCardsResumeAndRetrySameDeal
  FreePlayQuestFlowTests/testKoreanReduceMotionAnswerRepeatTapAndReopen
  NavigationChromeTests/testEnglishLightNavigationControls
  NavigationChromeTests/testRowJustAboveTheTabBarTakesATap
  NavigationChromeTests/testSwipeBackBesideAnAnswerGivesNoAnswer
  NavigationChromeTests/testScrollingTheCourseOpensNoLesson
  NavigationChromeTests/testTapBesideAnOpenMenuPressesNothing
  BeginnerReleaseTests/testLegacyTerminologyPreferencesUseOneLearningPolicy
  HandRerunFlowTests/testKoreanResultRunsAgainFromEveryStreetWithoutMovingTheFelt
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
  ChartFirstUseFlowTests/testBeginnerLessonQuestionStartsWithChartFoldedSoItCanBeAnsweredAlone
  ChartFirstUseFlowTests/testSwitchCutByThePanelTakesATap
  NumericalRevealFlowTests/testDraggingTheRevealFoldsAndUnfoldsIt
  DeviceFeedbackSettingsTests/testShareButtonsOpenTheSystemSheet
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
  build_and_test "$logs/focused-ui.log" "$test_simulator" -scheme GlassTable \
    "${tests[@]/#/-only-testing:GlassTableUITests/}" || { tail -100 "$logs/focused-ui.log"; exit 1; }
  tail -30 "$logs/focused-ui.log"
}

# Opens the Release build without demo hooks. In CI it follows the unit tests on their
# simulator. It used to run on the runner with the shipping Xcode. One release job in four
# failed there, and then all four that started the simulator ahead of the tests (D87).
part_release_smoke() {
  test_simulator=$(first_iphone)
  # The launch measurement in the same class stays out: it has no limit to compare with, and a
  # runner's simulator hung while closing the app for it. The full UI suite still runs it.
  build_and_test "$logs/release-smoke.log" "$test_simulator" -scheme GlassTableReleaseSmoke \
    -configuration Release -derivedDataPath .build/ci-release-smoke ONLY_ACTIVE_ARCH=YES \
    -only-testing:GlassTableUITests/ReleaseSmokeTests/testLaunchAndOpenStudyGuideWithoutDemoHooks || { tail -100 "$logs/release-smoke.log"; exit 1; }
  tail -30 "$logs/release-smoke.log"
}

# The device build and its bundle, without a simulator. CI does this with the shipping Xcode.
part_release() {
  xcodebuild -project GlassTable.xcodeproj -scheme GlassTable \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath .build/ci-release CODE_SIGNING_ALLOWED=NO build > "$logs/release-build.log" 2>&1 || { tail -100 "$logs/release-build.log"; exit 1; }
  python3 tools/verify_release.py .build/ci-release/Build/Products/Release-iphoneos/GlassTable.app
}

logs=.
if ! in_ci && [ "$fast" -eq 0 ]; then
  [ "$part" = release ] || need_local_simulator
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
    release-smoke) part_release_smoke ;;
    focused-ui) part_focused_ui ;;
    release) part_release ;;
    "") part_unit; part_release_smoke; part_focused_ui; part_release ;;
  esac
fi

echo "GATE: PASS"
