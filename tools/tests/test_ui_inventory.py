import unittest
from tools.ui_inventory import reconcile


class InventoryTests(unittest.TestCase):
    def test_missing_duplicate_failed_and_unexpected_skip(self):
        passed = "Test Case '-[GlassTableUITests.Flow testOne]' passed (1.234 seconds)."
        methods = {'Flow': {'testOne'}, 'UXAuditCrawl': {'testOne'}}
        audit = passed.replace('Flow', 'UXAuditCrawl').replace('passed', 'skipped')
        self.assertEqual(len(reconcile(methods, list(methods), [passed, audit])), 2)
        for lines in ([], [passed, passed], [passed, audit], [passed.replace('passed', 'failed')],
                      [passed.replace('passed', 'skipped')], [passed.replace('One', 'Two')]):
            with self.subTest(lines=lines), self.assertRaises(ValueError):
                reconcile(methods, ['Flow'], lines)
