import os
from pathlib import Path
import re
import subprocess
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).parents[2]
WORKFLOW = ROOT / '.github/workflows/release.yml'
STEP = 'Require passing checks on this commit'

# Answers like gh with --jq. FAIL names the one call that fails, and a failed call prints its
# error body where the answer would be, as gh does.
GH = '''#!/bin/bash
case "$2" in
  *ci.yml/runs*) call=ci answer=$CI_RUNS ;;
  */jobs*) call=jobs answer=$GATES ;;
  *ui-tests.yml/runs*) call=ui answer=$UI_RUNS ;;
  *engine-gate.yml/runs*head_sha*) call=engine answer=$ENGINE_HERE ;;
  *engine-gate.yml/runs*branch=main*) call=engine_main answer=$ENGINE_MAIN ;;
  *) echo "unexpected call: $2" >&2; exit 9 ;;
esac
if [ "$FAIL" = "$call" ]; then
  echo '{"message":"Server Error","status":"502"}'
  exit 1
fi
[ -z "$answer" ] || echo "$answer"
'''

PASSING = {'CI_RUNS': '11', 'GATES': 'success', 'UI_RUNS': '22', 'ENGINE_HERE': '',
           'ENGINE_MAIN': 'success', 'FAIL': ''}


def step_script():
    lines = WORKFLOW.read_text().splitlines()
    start = lines.index(f'      - name: {STEP}')
    start = lines.index('        run: |', start) + 1
    end = next(i for i in range(start, len(lines)) if lines[i].startswith('      - '))
    return textwrap.dedent('\n'.join(lines[start:end])) + '\n'


class ReleaseChecksTests(unittest.TestCase):
    def accepts(self, **changes):
        with tempfile.TemporaryDirectory() as folder:
            gh = Path(folder) / 'gh'
            gh.write_text(GH)
            gh.chmod(0o755)
            env = {**PASSING, **changes, 'PATH': f'{folder}{os.pathsep}{os.environ["PATH"]}',
                   'GITHUB_REPOSITORY': 'owner/repo', 'GITHUB_SHA': 'abc', 'GITHUB_REF_NAME': 'v1.2-44'}
            # Actions runs a step with bash -e.
            done = subprocess.run(['bash', '-ec', step_script()], env=env, capture_output=True, text=True)
        self.assertNotIn('unexpected call', done.stderr)
        return done.returncode == 0

    def test_accepts_a_commit_whose_checks_passed(self):
        self.assertTrue(self.accepts())
        self.assertTrue(self.accepts(CI_RUNS='11\n12', ENGINE_HERE='success', ENGINE_MAIN='failure'))

    def test_refuses_a_commit_without_a_passing_run_that_tested_it(self):
        for changes in ({'CI_RUNS': ''}, {'GATES': 'skipped'}, {'GATES': 'skipped,success'}, {'UI_RUNS': ''},
                        {'ENGINE_HERE': 'failure'}, {'ENGINE_HERE': 'in_progress'}, {'ENGINE_MAIN': 'failure'}):
            with self.subTest(changes):
                self.assertFalse(self.accepts(**changes))

    def test_refuses_when_github_does_not_answer(self):
        for call in ('ci', 'jobs', 'ui', 'engine', 'engine_main'):
            with self.subTest(call):
                self.assertFalse(self.accepts(FAIL=call))

    def test_ci_runs_every_gate_part_under_a_name_the_release_looks_for(self):
        steps = (ROOT / '.github/workflows/ci.yml').read_text().split('\n      - ')
        gates = [step for step in steps if 'scripts/check.sh' in step]
        for step in gates:
            self.assertTrue(step.startswith('name: Gate ('), step)
        parts = re.search(r'case "\$part" in ""\|(\S+)\) ;;', (ROOT / 'scripts/check.sh').read_text())
        self.assertEqual({re.search(r'--part (\S+)', step)[1] for step in gates}, set(parts[1].split('|')))

    def test_every_ui_test_the_gate_names_exists(self):
        # A renamed test must not leave the gate unnoticed.
        named = re.findall(r'^ +(?:-only-testing:GlassTableUITests/)?(\w+Tests)(?:/(\w+))?(?: |$)',
                           (ROOT / 'scripts/check.sh').read_text(), re.MULTILINE)
        self.assertIn('ReleaseSmokeTests', dict(named))
        self.assertGreater(len(named), 15)
        sources = [path.read_text() for path in (ROOT / 'GlassTable/UITests').rglob('*.swift')]
        for suite, test in named:
            with self.subTest(suite=suite, test=test):
                self.assertTrue(any(f'class {suite}:' in text and (not test or f'func {test}()' in text)
                                    for text in sources))


if __name__ == '__main__':
    unittest.main()
