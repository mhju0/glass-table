from pathlib import Path
import unittest

SOURCES = Path(__file__).parents[2] / 'GlassTable/Sources'


class AppSourcesTests(unittest.TestCase):
    def test_only_the_share_button_shares(self):
        # On iOS 17 a ShareLink can crash the app as soon as it is drawn. A UIActivityItemsConfiguration
        # opens the sheet, but what it hands over reached Reminders and Files wrongly or not at all.
        for other_way in ('ShareLink(', 'UIActivityItemsConfiguration('):
            using = [path.name for path in sorted(SOURCES.rglob('*.swift')) if other_way in path.read_text()]
            self.assertEqual(using, [], other_way)
        self.assertIn('UIActivityViewController(activityItems:',
                      (SOURCES / 'DesignSystem/ShareButton.swift').read_text())

    def test_every_drag_takes_its_touch(self):
        # A SwiftUI DragGesture leaves the button it starts on pressed, so a swipe back also gave an answer.
        using = [path.name for path in sorted(SOURCES.rglob('*.swift')) if 'DragGesture(' in path.read_text()]
        self.assertEqual(using, [], 'Use TouchTakingDrag')
