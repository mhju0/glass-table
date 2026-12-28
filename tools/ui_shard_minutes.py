"""Measure test-class minutes from a finished full UI run, for the shard table in
.github/workflows/ui-tests.yml.

    gh run download <run-id> --pattern 'ui-observer-shard-*' --dir <folder>
    python3 tools/ui_shard_minutes.py <folder>

Only first attempts count. A retry runs in a fresh runner and would add its launch time.
"""
import collections
import json
from pathlib import Path
import re
import sys

RESULT = re.compile(r"Test Case '-\[GlassTableUITests\.(\w+) \w+\]' (?:passed|failed|skipped) \(([0-9.]+) seconds\)")


def class_minutes(timelines):
    seconds = collections.Counter()
    for timeline in timelines:
        for line in timeline.splitlines():
            event = json.loads(line)
            match = RESULT.search(event.get('line', '')) if event['event'] == 'test' else None
            if match:
                seconds[match[1]] += float(match[2])
    return sorted(((name, round(total / 60, 1)) for name, total in seconds.items()),
                  key=lambda item: (-item[1], item[0]))


if __name__ == '__main__':
    paths = sorted(Path(sys.argv[1]).glob('*/ui-tests-observer/timeline.jsonl'))
    if not paths:
        sys.exit(f'No ui-tests-observer/timeline.jsonl under {sys.argv[1]}')
    measured = class_minutes(path.read_text() for path in paths)
    for name, minutes in measured:
        print(f"'{name}': {minutes},")
    print(f'{len(paths)} shards, {len(measured)} classes, {sum(m for _, m in measured):.0f} min', file=sys.stderr)
