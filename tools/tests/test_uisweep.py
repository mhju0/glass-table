"""Exercise destructive/failure boundaries without booting real simulators."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


FAKE_TOOL = '''#!/usr/bin/env python3
import json, os, pathlib, sys
name, args = pathlib.Path(sys.argv[0]).name, sys.argv[1:]
root = pathlib.Path(os.environ['FAKE_ROOT'])
with (root / 'calls').open('a') as log:
    log.write(json.dumps([name] + args) + '\\n')
stage = args[1] if name == 'xcrun' else name
if stage == os.environ.get('FAIL_STAGE') and args[0] not in ('-version', '--version'):
    sys.exit(1)
if name == 'xcodebuild':
    if args[0] == '-version':
        print('Xcode 26.6')
    else:
        derived = pathlib.Path(args[args.index('-derivedDataPath') + 1])
        (derived / 'Build/Products/Debug-iphonesimulator/GlassTable.app').mkdir(parents=True, exist_ok=True)
elif name == 'xcrun':
    if stage == 'list':
        device = {'name': 'iPhone 17', 'deviceTypeIdentifier': 'type'}
        print(json.dumps({'devices': {'iOS-26-5': [device], 'iOS-26-0': [device]}}))
    elif stage == 'create':
        print('DISPOSABLE-DEVICE')
    elif stage == 'io':
        pathlib.Path(args[-1]).write_bytes(b'png')
'''


class UISweepTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'tools').mkdir()
        shutil.copy(Path(__file__).parents[1] / 'uisweep.sh', self.root / 'tools/uisweep.sh')
        for file in ('project.yml', 'GlassTableEngine/Package.swift',
                     'GlassTableDrills/Package.swift', 'GlassTable/Sources/App.swift'):
            path = self.root / file
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('fixture')
        bin_dir = self.root / 'bin'
        bin_dir.mkdir()
        for name in ('xcodebuild', 'xcodegen', 'xcrun', 'sleep'):
            path = bin_dir / name
            path.write_text(FAKE_TOOL)
            path.chmod(0o755)
        self.env = dict(os.environ, PATH=f'{bin_dir}:{os.environ["PATH"]}',
                        FAKE_ROOT=str(self.root), GT_SIM='iPhone 17')
        self.env.pop('GT_CONTENT_SIZE', None)
        self.env.pop('GT_APPEARANCE', None)
        self.env.pop('GT_LANGUAGE', None)

    def run_sweep(self, *args, fail=''):
        return subprocess.run(['bash', str(self.root / 'tools/uisweep.sh'), *args],
                              env=dict(self.env, FAIL_STAGE=fail), capture_output=True, text=True)

    def calls(self):
        path = self.root / 'calls'
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def test_build_failure_never_installs_a_stale_app(self):
        for stage in ('xcodegen', 'xcodebuild'):
            with self.subTest(stage=stage):
                result = self.run_sweep('--screen', 'today', fail=stage)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(self.calls()[-1][0], stage)
                self.assertEqual(self.calls()[-1][-1], 'generate' if stage == 'xcodegen' else 'build')
                self.assertFalse(any(c[0] == 'xcrun' for c in self.calls()))

    def test_launch_and_capture_failures_delete_only_the_disposable_device(self):
        for stage in ('ui', 'launch', 'io'):
            with self.subTest(stage=stage):
                result = self.run_sweep('--screen', 'today', fail=stage)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(self.calls()[-1], ['xcrun', 'simctl', 'delete', 'DISPOSABLE-DEVICE'])
                self.assertFalse(list((self.root / '.uisweep').glob('*/captured.txt')))

    def test_failed_boot_retries_once_then_cleans_up(self):
        result = self.run_sweep('--screen', 'today', fail='bootstatus')
        self.assertNotEqual(result.returncode, 0)
        boots = [c for c in self.calls() if c[:3] == ['xcrun', 'simctl', 'bootstatus']]
        self.assertEqual(len(boots), 2)
        self.assertEqual(self.calls()[-1], ['xcrun', 'simctl', 'delete', 'DISPOSABLE-DEVICE'])

    def test_each_capture_starts_with_fresh_data_and_this_checkouts_app(self):
        result = self.run_sweep('--screen', 'today', '--screen', 'today-empty')
        self.assertEqual(result.returncode, 0, result.stderr)
        installs = [c for c in self.calls() if c[:3] == ['xcrun', 'simctl', 'install']]
        self.assertEqual(len(installs), 4)
        self.assertTrue(all(c[-1].startswith(str(self.root / '.build')) for c in installs))
        created = next(c for c in self.calls() if c[:3] == ['xcrun', 'simctl', 'create'])
        self.assertEqual(created[-1], 'iOS-26-5', "runtime order is not a version order")
        self.assertIn(['xcrun', 'simctl', 'uninstall', 'DISPOSABLE-DEVICE',
                       'com.michaelju.glasstable'], self.calls())
        self.assertEqual(len(list((self.root / '.uisweep').rglob('*.png'))), 4)

    def test_default_captures_normal_and_ax5_in_separate_directories(self):
        result = self.run_sweep('--screen', 'today')
        self.assertEqual(result.returncode, 0, result.stderr)
        sizes = [c[-1] for c in self.calls() if 'content_size' in c]
        self.assertEqual(sizes, ['large', 'accessibility-extra-extra-extra-large'])
        output = Path(result.stdout.strip().splitlines()[-1])
        for size in sizes:
            self.assertTrue((output / size / 'today.png').is_file())
            self.assertIn(f'{size}/today', (output / 'captured.txt').read_text())
            self.assertIn(size, (output / 'run.txt').read_text())

    def test_explicit_content_size_runs_only_that_category(self):
        self.env['GT_CONTENT_SIZE'] = 'extra-large'
        result = self.run_sweep('--screen', 'today')
        self.assertEqual(result.returncode, 0, result.stderr)
        sizes = [c[-1] for c in self.calls() if 'content_size' in c]
        self.assertEqual(sizes, ['extra-large'])
        self.assertEqual(len(list((self.root / '.uisweep').rglob('*.png'))), 1)

    def test_invalid_content_size_fails_before_building(self):
        self.env['GT_CONTENT_SIZE'] = '../outside'
        result = self.run_sweep('--screen', 'today')
        self.assertEqual(result.returncode, 2)
        self.assertIn('unknown content size', result.stderr)
        self.assertEqual(self.calls(), [])

    def test_light_appearance_is_applied_and_recorded(self):
        self.env['GT_APPEARANCE'] = 'light'
        result = self.run_sweep('--screen', 'today')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(['xcrun', 'simctl', 'ui', 'DISPOSABLE-DEVICE',
                       'appearance', 'light'], self.calls())
        output = Path(result.stdout.strip().splitlines()[-1])
        self.assertIn('appearance=light', (output / 'run.txt').read_text())

    def test_invalid_appearance_fails_before_building(self):
        self.env['GT_APPEARANCE'] = 'sepia'
        result = self.run_sweep('--screen', 'today')
        self.assertEqual(result.returncode, 2)
        self.assertIn('unknown appearance', result.stderr)
        self.assertEqual(self.calls(), [])

    def test_english_language_is_recorded(self):
        self.env['GT_LANGUAGE'] = 'en'
        result = self.run_sweep('--screen', 'learn')
        self.assertEqual(result.returncode, 0, result.stderr)
        output = Path(result.stdout.strip().splitlines()[-1])
        self.assertIn('language=en', (output / 'run.txt').read_text())

    def test_invalid_language_fails_before_building(self):
        self.env['GT_LANGUAGE'] = 'fr'
        result = self.run_sweep('--screen', 'learn')
        self.assertEqual(result.returncode, 2)
        self.assertIn('unknown language', result.stderr)
        self.assertEqual(self.calls(), [])

    def test_no_build_reuses_matching_artifact_and_rejects_edits(self):
        self.assertEqual(self.run_sweep('--screen', 'today').returncode, 0)
        self.assertEqual(self.run_sweep('--no-build', '--screen', 'today').returncode, 0)
        (self.root / 'GlassTable/Sources/App.swift').write_text('edited')
        before = self.calls()
        result = self.run_sweep('--no-build', '--screen', 'today')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('No matching sweep build', result.stderr)
        self.assertEqual(self.calls()[len(before):], [
            ['xcodebuild', '-version'], ['xcodebuild', '-version', '-sdk', 'iphonesimulator'],
            ['xcodegen', '--version']])

    def test_matrix_and_modified_product(self):
        result = self.run_sweep('--matrix', '--screen', 'today')
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls()
        self.assertEqual(sum(c[-1] == 'build' for c in calls), 1)
        self.assertEqual(sum(c[2:3] == ['create'] for c in calls), 1)
        self.assertEqual(sum(c[2:3] == ['uninstall'] for c in calls), 7)
        captures = next((self.root / '.uisweep').glob('*/captured.txt'))
        self.assertEqual(set(captures.read_text().splitlines()), {
            f'{lang}/{theme}/{size}/today' for lang in ('ko', 'en')
            for theme in ('light', 'dark') for size in ('large', 'accessibility-extra-extra-extra-large')})
        (next(self.root.rglob('GlassTable.app')) / 'changed').touch()
        self.assertNotEqual(self.run_sweep('--no-build', '--screen', 'today').returncode, 0)

    def test_hash_failure_stops_build_and_reuse(self):
        self.assertEqual(self.run_sweep('--screen', 'today').returncode, 0)
        script = self.root / 'tools/uisweep.sh'
        script.write_text(script.read_text().replace('artifact_hash() {', 'artifact_hash() { return 9;'))
        before = len(self.calls())
        for args in [('--no-build',), ()]:
            self.assertEqual(self.run_sweep(*args, '--screen', 'today').returncode, 9)
        self.assertFalse(any(c[0] == 'xcrun' for c in self.calls()[before:]))
        self.assertFalse((self.root / '.build/uisweep/source-fingerprint').exists())

    def test_external_override_blocks_generation_and_reuse(self):
        self.env['XCODE_XCCONFIG_FILE'] = str(self.root / 'external.xcconfig')
        for args in [(), ('--no-build',)]:
            result = self.run_sweep(*args, '--screen', 'today')
            self.assertEqual(result.returncode, 2)
            self.assertIn('External Xcode configuration', result.stderr)
        self.assertEqual(self.calls(), [])

    def test_invalid_screen_fails_before_building(self):
        self.assertEqual(self.run_sweep('--screen', 'typo').returncode, 2)
        self.assertEqual(self.calls(), [])


if __name__ == '__main__':
    unittest.main()
