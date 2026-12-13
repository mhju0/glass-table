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

    def test_retry_requires_matching_failure_and_complete_first_attempt(self):
        failed = "Test Case '-[GlassTableUITests.Flow testOne]' failed (1.234 seconds)."
        passed = failed.replace('failed', 'passed')
        methods = {'Flow': {'testOne'}}
        retry = [('Flow', 'testOne')]
        reconcile(methods, methods, [failed], retry)
        reconcile(methods, methods, [passed], allow_audit_skip=False)
        for lines in ([passed], [], [failed, failed]):
            with self.assertRaises(ValueError):
                reconcile(methods, methods, lines, retry)
        with self.assertRaises(ValueError):
            reconcile({'Flow': {'testOne', 'testTwo'}}, ['Flow'], [failed], retry)
        with self.assertRaises(ValueError):
            reconcile({'UXAuditCrawl': {'testOne'}}, ['UXAuditCrawl'],
                      [passed.replace('Flow', 'UXAuditCrawl').replace('passed', 'skipped')],
                      allow_audit_skip=False)
