from pathlib import Path
import unittest

SOURCES = Path(__file__).parents[2] / 'GlassTable/Sources'


class AppSourcesTests(unittest.TestCase):
    def test_no_share_link(self):
        # On iOS 17 a ShareLink can crash the app as soon as it is drawn: ShareButton takes its place.
        using = [path.name for path in sorted(SOURCES.rglob('*.swift')) if 'ShareLink(' in path.read_text()]
        self.assertEqual(using, [])
        self.assertIn('struct ShareButton', (SOURCES / 'DesignSystem/ShareButton.swift').read_text())
