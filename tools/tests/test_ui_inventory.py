from pathlib import Path
import re
import unittest
from tools.ui_inventory import OPT_IN, reconcile

UI_TESTS = Path(__file__).parents[2] / 'GlassTable/UITests'


class InventoryTests(unittest.TestCase):
    def test_only_the_dark_twins_that_ask_for_screenshots_may_skip(self):
        name = 'BilingualConsistencyB20Tests'
        source = (UI_TESTS / f'{name}.swift').read_text()
        asking = set(re.findall(r'func (test\w+)\(\) throws \{\s*try requireScreenshots\(\)', source))
        self.assertEqual(asking, OPT_IN[name])
        skipped = "Test Case '-[GlassTableUITests.%s %s]' skipped (0.012 seconds)."
        for test in asking:
            reconcile({name: {test}}, [name], [skipped % (name, test)])
        with self.assertRaises(ValueError):
            reconcile({name: {'testAX5LightCaptureMatrix'}}, [name], [skipped % (name, 'testAX5LightCaptureMatrix')])

    def test_missing_duplicate_failed_and_unexpected_skip(self):
        passed = "Test Case '-[GlassTableUITests.Flow testOne]' passed (1.234 seconds)."
        twins, twin = 'BilingualConsistencyB20Tests', 'testAX5DarkCaptureMatrix'
        methods = {'Flow': {'testOne'}, twins: {twin}}
        dark = f"Test Case '-[GlassTableUITests.{twins} {twin}]' skipped (0.012 seconds)."
        self.assertEqual(len(reconcile(methods, list(methods), [passed, dark])), 2)
        for lines in ([], [passed, passed], [passed, dark], [passed.replace('passed', 'failed')],
                      [passed.replace('passed', 'skipped')], [passed.replace('One', 'Two')]):
            with self.subTest(lines=lines), self.assertRaises(ValueError):
                reconcile(methods, ['Flow'], lines)

    def test_retry_requires_matching_failure_and_complete_first_attempt(self):
        failed = "Test Case '-[GlassTableUITests.Flow testOne]' failed (1.234 seconds)."
        passed = failed.replace('failed', 'passed')
        methods = {'Flow': {'testOne'}}
        twins, twin = 'BilingualConsistencyB20Tests', 'testAX5DarkCaptureMatrix'
        dark = f"Test Case '-[GlassTableUITests.{twins} {twin}]' skipped (0.012 seconds)."
        retry = [('Flow', 'testOne')]
        reconcile(methods, methods, [failed], retry)
        reconcile(methods, methods, [passed], allow_opt_in_skip=False)
        for lines in ([passed], [], [failed, failed]):
            with self.assertRaises(ValueError):
                reconcile(methods, methods, lines, retry)
        with self.assertRaises(ValueError):
            reconcile({'Flow': {'testOne', 'testTwo'}}, ['Flow'], [failed], retry)
        with self.assertRaises(ValueError):
            reconcile({twins: {twin}}, [twins], [dark], allow_opt_in_skip=False)
