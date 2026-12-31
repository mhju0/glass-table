import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).parents[2]

# Two tests of one shard. The first fails, with the error of the case.
FIRST = '''Test Case '-[GlassTableUITests.FlowTests testOne]' started.
    t =     0.00s Start Test at 2026-12-30 13:01:25.019
    t =     0.55s Set Up
<unknown>:0: error: -[GlassTableUITests.FlowTests testOne] : %s
Test Case '-[GlassTableUITests.FlowTests testOne]' failed (90.996 seconds).
Test Case '-[GlassTableUITests.FlowTests testTwo]' started.
    t =     0.00s Start Test at 2026-12-30 13:02:56.120
Test Case '-[GlassTableUITests.FlowTests testTwo]' %s (4.000 seconds).
'''
SECOND = "Test Case '-[GlassTableUITests.FlowTests testOne]' passed (80.000 seconds).\n"

APP = '<XCUIApplicationImpl: 0x60000172b540 com.michaelju.glasstable at /Users/runner/GlassTable.app>'
# As runs 52970598633 and 52897457918 wrote them.
MISSED = (f'Failed to launch {APP} via Xcode: Timed out while launching application via Xcode.',
          f'Failed to get launch progress for {APP}: No failure details provided')

# The line of run 52749192294, shortened after the first destination.
LOST = ('canceling paths contacts: [pathIndex: 2; touchIdentifier: 86; touching; locked; destinations: '
        '((hitTest); contextID: 0x3A73132D; clientPort: 0x3E4B7)] -- HID (ts:(null))')

XCRUN = '''#!/bin/bash
case "$*" in
  'simctl list devices available -j')
    echo "{\\"devices\\": {\\"$TEST_RUNTIME\\": [{\\"name\\": \\"$TEST_DEVICE\\", \\"udid\\": \\"SIM\\"}]}}" ;;
  'simctl bootstatus SIM -b') ;;
  'simctl spawn SIM log show '*) [ -f simulator.log ] && cat simulator.log ;;
  *) echo "unexpected call: $*" >&2; exit 9 ;;
esac
'''
XCODEBUILD = '''#!/bin/bash
echo "$*" >> calls
case "$*" in
  *test-without-building) cat second.log ;;
  *) cat first.log; exit 65 ;;
esac
'''


def step_script():
    lines = (ROOT / '.github/workflows/ui-tests.yml').read_text().splitlines()
    start = lines.index('        run: |', lines.index('      - name: Run UI tests')) + 1
    end = next(i for i in range(start, len(lines)) if lines[i].startswith('      - '))
    return textwrap.dedent('\n'.join(lines[start:end])) + '\n'


class MachineFaultTests(unittest.TestCase):
    def shard(self, lost_at, error='XCTAssertTrue failed', second_test='passed', allowed=''):
        """Runs the workflow's step. Returns whether it passed, the retries it asked for and its output."""
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            for name, text in (('xcrun', XCRUN), ('xcodebuild', XCODEBUILD)):
                (home / 'bin').mkdir(exist_ok=True)
                (home / 'bin' / name).write_text(text)
                (home / 'bin' / name).chmod(0o755)
            (home / 'tools').symlink_to(ROOT / 'tools')
            (home / 'GlassTable/UITests').mkdir(parents=True)
            (home / 'GlassTable/UITests/FlowTests.swift').write_text(
                'final class FlowTests: XCTestCase {\n    func testOne() {}\n    func testTwo() {}\n}\n')
            (home / 'only-testing.txt').write_text('-only-testing:GlassTableUITests/FlowTests\n')
            (home / 'first.log').write_text(FIRST % (error, second_test))
            (home / 'second.log').write_text(SECOND)
            if lost_at is not None:
                events = [{'timestamp': f'2026-12-30 {time}.575296+0000', 'eventMessage': LOST} for time in lost_at]
                (home / 'simulator.log').write_text(
                    '\n'.join(map(json.dumps, [*events, {'count': len(events), 'finished': 1}])) + '\n')
            env = {'PATH': f'{home / "bin"}{os.pathsep}{os.environ["PATH"]}', 'HOME': folder,
                   'TEST_DEVICE': 'iPhone', 'TEST_RUNTIME': 'iOS', 'FLAKY_ALLOWED': allowed}
            # Actions runs a step with bash -e.
            done = subprocess.run(['bash', '-ec', step_script()], cwd=home, env=env, capture_output=True, text=True)
            self.assertNotIn('unexpected call', done.stderr)
            retries = [call for call in (home / 'calls').read_text().splitlines()
                       if call.endswith('test-without-building')]
        return done.returncode == 0, retries, done.stdout + done.stderr

    def test_a_test_that_lost_a_touch_runs_once_more(self):
        passed, retries, output = self.shard(['13:02:44'])
        self.assertTrue(passed, output)
        self.assertEqual(len(retries), 1)
        self.assertIn('-only-testing:GlassTableUITests/FlowTests/testOne ', retries[0])
        self.assertNotIn('testTwo', retries[0])
        self.assertIn('::warning::The simulator lost a touch during FlowTests/testOne at 13:02:44.', output)
        self.assertIn('::warning::Flaky, passed on retry: FlowTests/testOne', output)

    def test_a_test_whose_start_xcode_missed_runs_once_more(self):
        for error in MISSED:
            with self.subTest(error):
                passed, retries, output = self.shard([], error=error)
                self.assertTrue(passed, output)
                self.assertEqual(len(retries), 1)
                self.assertIn('::warning::Xcode missed the start of the app in FlowTests/testOne.', output)

    def test_any_other_failure_fails_the_shard_at_once(self):
        cases = {
            'nothing was lost': dict(lost_at=[]),
            'it was lost before the test or in the next one': dict(lost_at=['13:01:20', '13:02:58']),
            'the log cannot be read': dict(lost_at=None),
            'a second test failed without a loss': dict(lost_at=['13:02:44'], second_test='failed'),
            'the start was missed only after another error': dict(
                lost_at=[], error='XCTAssertTrue failed\n<unknown>:0: error: '
                                  f'-[GlassTableUITests.FlowTests testOne] : {MISSED[0]}'),
        }
        for name, case in cases.items():
            with self.subTest(name):
                passed, retries, output = self.shard(**case)
                self.assertFalse(passed)
                self.assertEqual(retries, [])
                self.assertIn('::error::Failed; not retried', output)

    def test_a_listed_test_still_runs_once_more(self):
        passed, retries, output = self.shard([], allowed='FlowTests/testOne')
        self.assertTrue(passed, output)
        self.assertEqual(len(retries), 1)


if __name__ == '__main__':
    unittest.main()
