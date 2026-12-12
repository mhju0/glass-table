"""Record a full local gate or compare a trusted local record after merge."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def inputs():
    if os.getenv('GT_WRITE_LEARN_GOLDENS') == '1':
        raise ValueError('Golden regeneration cannot verify a candidate')
    if output('git', 'status', '--porcelain', '--untracked-files=all'):
        raise ValueError('Gate evidence requires a clean checkout')
    if os.getenv('CI') or os.getenv('GITHUB_ACTIONS'):
        raise ValueError('Local verification only')
    udid = os.environ['GATE_SIMULATOR_UDID']
    devices = json.loads(output('xcrun', 'simctl', 'list', 'devices', 'available', '-j'))
    runtime, device = next((r, d) for r, group in devices['devices'].items()
                           for d in group if d['udid'] == udid and d['name'].startswith('Audit '))
    runtimes = json.loads(output('xcrun', 'simctl', 'list', 'runtimes', '-j'))['runtimes']
    build = next(r['buildversion'] for r in runtimes if r['identifier'] == runtime)
    source_dirs = ['GlassTable/Sources', 'GlassTable/Resources', 'GlassTable/Tests', 'GlassTable/UITests']
    for package in ('GlassTableEngine', 'GlassTableDrills'):
        source_dirs.extend([package + '/Sources', package + '/Tests'])
    if output('git', 'ls-files', '--others', '--ignored', '--exclude-standard', '--', *source_dirs):
        raise ValueError('Ignored source inputs require inspection')
    config = {k: os.getenv(k) for k in ('DEVELOPER_DIR', 'SDKROOT', 'TOOLCHAINS',
              'XCODE_XCCONFIG_FILE', 'SWIFTFLAGS', 'PATH', 'GT_MEASURE_SAVE', 'LANG', 'TZ')}
    if config['XCODE_XCCONFIG_FILE']:
        raise ValueError('External build overrides are unsupported')
    return dict(tree=output('git', 'rev-parse', 'HEAD^{tree}'), clean=True,
                checkout=str(ROOT), host=output('uname', '-mr'), environment=config,
                xcode=output('xcodebuild', '-version'), developer=output('xcode-select', '-p'),
                sdk=[output('xcrun', '--sdk', sdk, '--show-sdk-build-version')
                     for sdk in ('iphoneos', 'iphonesimulator')],
                swift=output('swift', '--version'), generator=output('xcodegen', '--version'),
                python=sys.version, simulator=[udid, runtime, build, device['deviceTypeIdentifier']],
                commands=[['swift', 'test', '-c', 'release', '--package-path', 'GlassTableEngine'],
                          ['scripts/check.sh']])


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify(record, current, log):
    if (record['version'] != 1 or record['inputs'] != current or record['status'] != [0, 0]
            or record['logHash'] != digest(log) or log.read_bytes().splitlines()[-1] != b'GATE: PASS'):
        raise ValueError('Evidence mismatch. Run a new full local gate.')
    return record['commit']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['record', 'verify'])
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    directory = args.directory.resolve()
    os.chdir(ROOT)
    manifest = directory / 'gate.json'
    log = directory / 'gate.log'
    current = inputs()
    commit = output('git', 'rev-parse', 'HEAD')
    if args.action == 'verify':
        original = verify(json.loads(manifest.read_text()), current, log)
        print('Direct' if original == commit else 'Equivalent tree', original, '->', commit)
        return

    directory.mkdir(parents=True, exist_ok=False)
    record = dict(version=1, inputs=current, commit=commit, status=[], seconds=[],
                  started=datetime.datetime.now(datetime.timezone.utc).isoformat(), log=str(log))
    with log.open('xb') as stream:
        for command in current['commands']:
            start = time.monotonic()
            code = subprocess.call(command, stdout=stream, stderr=subprocess.STDOUT)
            record['status'].append(code)
            record['seconds'].append(time.monotonic() - start)
            if code:
                raise SystemExit(code)
    record['logHash'] = digest(log)
    verify(record, inputs(), log)
    if output('git', 'rev-parse', 'HEAD') != commit:
        raise ValueError('HEAD changed during verification')
    manifest.write_text(json.dumps(record, indent=2) + '\n')
    print(log.read_text(errors='replace').splitlines()[-1])


if __name__ == '__main__':
    main()
