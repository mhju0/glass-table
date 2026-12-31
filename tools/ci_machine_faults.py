#!/usr/bin/env python3
"""Failed UI tests in which the test machine failed and not the app. Those earn one retry.

A lost touch. Now and then the simulator keeps two records of one finger, and the record that
saw it land never hears that it was lifted. The app gets a canceled touch and rightly does
nothing, so the test fails at whatever it waited for next. Only the simulator's own log tells
this apart from a dead button: it cancels a contact that is still "touching".

A missed start. Now and then Xcode gives up on starting the app after a minute, or the app runs
and Xcode never hears of it. The test's log says so, and in other words than for an app that
crashes, quits or hangs at its start (tried with Xcode 27.3).

Reads failed tests (`Class/testMethod`) on stdin and prints those with neither. The others are
named in a warning. Without a readable log of the simulator no touch is excused.

  --log ui-tests.log --simulator UDID    in the run itself
  --log ui-tests.log --archive PATH      afterwards, on the exported system.logarchive

An archive shows its times in this Mac's zone, and the test log of a GitHub run is in UTC:
start the second form with TZ=UTC.
"""
import argparse
from datetime import datetime, timedelta
import json
import re
import subprocess
import sys

STARTED = re.compile(r"^Test Case '-\[GlassTableUITests\.(\w+) (\w+)\]' started\.")
START_TIME = re.compile(r'^\s*t =\s+[\d.]+s Start Test at (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+)')
FAILED = re.compile(r"^Test Case '-\[GlassTableUITests\.(\w+) (\w+)\]' failed \(([\d.]+) seconds\)")
ERROR = re.compile(r'error: -\[GlassTableUITests\.(\w+) (\w+)\] : (.*)')
# The line that both known losses left (runs 52699093153 and 52749192294).
LOST = ('process == "backboardd" AND category == "TouchEvents" AND eventMessage CONTAINS "canceling paths" '
        'AND eventMessage CONTAINS "; touching;" AND eventMessage CONTAINS " -- HID "')
# What the known misses left (runs 52897457918 and 52970598633, always a shard's first tests).
MISSED = re.compile(r'Failed to launch <XCUIApplication.*> via Xcode: Timed out while launching application via Xcode'
                    r'|Failed to get launch progress for <XCUIApplication.*>: No failure details provided')


def failed_windows(lines):
    """{test: (start, end)} for every failed test, in the clock of the Mac that ran it."""
    test, start, found = None, None, {}
    for line in lines:
        if match := STARTED.match(line):
            test, start = f'{match[1]}/{match[2]}', None
        elif start is None and (match := START_TIME.match(line)):
            start = datetime.fromisoformat(match[1])
        elif start and (match := FAILED.match(line)) and test == f'{match[1]}/{match[2]}':
            found[test] = (start, start + timedelta(seconds=float(match[3])))
    return found


def missed_starts(lines):
    """The tests whose first error is a start that Xcode missed."""
    first = {}
    for line in lines:
        if match := ERROR.search(line):
            first.setdefault(f'{match[1]}/{match[2]}', match[3])
    return {test for test, error in first.items() if MISSED.match(error)}


def lost_touches(log_command):
    """When each touch was lost, in the clock of the Mac that ran the simulator."""
    out = subprocess.run([*log_command, '--style', 'ndjson', '--predicate', LOST],
                         check=True, capture_output=True, text=True, timeout=600).stdout
    events = (json.loads(line) for line in out.splitlines() if line.startswith('{'))
    # The last line only counts the events.
    return [datetime.strptime(event['timestamp'][:26], '%Y-%m-%d %H:%M:%S.%f')
            for event in events if 'eventMessage' in event]


def split(failed, windows, lost, missed):
    """(tests that nothing excuses, {test: what the machine did}), in input order."""
    excused = {}
    for test in failed:
        start, end = windows.get(test, (None, None))
        when = next((time for time in lost if start and start <= time <= end), None)
        if test in missed:
            excused[test] = f'Xcode missed the start of the app in {test}.'
        elif when:
            excused[test] = f'The simulator lost a touch during {test} at {when:%H:%M:%S}.'
    return [test for test in failed if test not in excused], excused


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('--log', required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--simulator')
    source.add_argument('--archive')
    args = parser.parse_args(argv)

    failed = [line.strip() for line in sys.stdin if line.strip()]
    if args.simulator:
        command = ['xcrun', 'simctl', 'spawn', args.simulator, 'log', 'show']
    else:
        command = ['/usr/bin/log', 'show', '--archive', args.archive]
    try:
        lost = lost_touches(command)
    except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
        print(f'::warning::The simulator\'s log could not be read: {error}', file=sys.stderr)
        lost = []
    with open(args.log, errors='replace') as log:
        lines = log.readlines()
    remaining, excused = split(failed, failed_windows(lines), lost, missed_starts(lines))
    for reason in excused.values():
        print(f'::warning::{reason}', file=sys.stderr)
    for test in remaining:
        print(test)
    return 0


if __name__ == '__main__':
    sys.exit(main())
