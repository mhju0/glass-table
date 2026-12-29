"""Reconcile selected XCTest methods against first-attempt output."""
import collections
from pathlib import Path
import re
import sys

# Tests that skip themselves unless an environment switch is set. Any other skip fails the
# inventory, so that no test drops out of the suite unnoticed.
OPT_IN = {
    'UXAuditCrawl': None,  # every method, GT_AUDIT_OUT
    'BilingualConsistencyB20Tests': {  # dark twins of light tests, GT_CAPTURE_EVIDENCE
        'testNormalDarkCaptureMatrixAndPairedRootHeadings', 'testAX5DarkCaptureMatrix',
        'testRemainingComparisonsB22Dark', 'testRemainingComparisonsB22DarkAX5'},
}


def is_opt_in(name, test):
    return name in OPT_IN and (OPT_IN[name] is None or test in OPT_IN[name])


def inventory(folder):
    methods = {}
    for path in folder.glob('*.swift'):
        sections = re.split(r'\bclass\s+(\w+)\s*:\s*XCTestCase\b', path.read_text())
        for name, body in zip(sections[1::2], sections[2::2]):
            tests = re.findall(r'\bfunc\s+(test\w*)\s*\(', body)
            if name in methods or not tests or len(tests) != len(set(tests)):
                raise ValueError(f'Check declarations in {path}: {name}')
            methods[name] = set(tests)
    return methods


def reconcile(methods, selected, lines, retry=(), allow_opt_in_skip=True):
    expected = {(name, test) for name in selected for test in methods[name]}
    pending = set(retry)
    seen = collections.Counter()
    skipped = []
    durations = []
    for line in lines:
        match = re.search(r"Test Case '-\[GlassTableUITests\.(\w+) (\w+)\]' (passed|skipped|failed) \(([0-9.]+) seconds\)", line)
        if not match:
            continue
        name, test, status, seconds = match.groups()
        seen[name, test] += 1
        if status == 'failed' and (name, test) in pending:
            pending.remove((name, test))
        elif status == 'skipped' and is_opt_in(name, test) and allow_opt_in_skip:
            skipped.append(test)
        elif status != 'passed':
            raise ValueError(f'{name}/{test} {status}')
        durations.append((float(seconds), name, test))
    extra = {key for key, count in seen.items() if count > 1 or key not in expected}
    if pending:
        raise ValueError(f'Retry list does not match first failures: {pending}')
    if not expected or expected != set(seen) or extra:
        raise ValueError(f'Missing {expected - set(seen)}, unexpected or repeated {extra}')
    print(f'Inventory {len(expected)}, opt-in skips {len(skipped)}, slowest {max(durations)}')
    return durations


if __name__ == '__main__':
    classes = [line.split('/')[-1] for line in Path('only-testing.txt').read_text().splitlines()]
    retry = [tuple(item.split('/')) for item in sys.argv[3:]]
    with open(sys.argv[1], errors='replace') as log:
        reconcile(inventory(Path('GlassTable/UITests')), classes, log, retry)
    if len(sys.argv) > 2:
        subset = collections.defaultdict(set)
        for name, test in retry:
            subset[name].add(test)
        with open(sys.argv[2], errors='replace') as log:
            reconcile(subset, subset, log, allow_opt_in_skip=False)
