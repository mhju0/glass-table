import json
import unittest
from tools.ui_shard_minutes import class_minutes


class ShardMinutesTests(unittest.TestCase):
    def test_sums_each_class_across_shards_and_ignores_other_events(self):
        def finished(name, status, seconds):
            return json.dumps({'event': 'test', 'line':
                               f"Test Case '-[GlassTableUITests.{name}]' {status} ({seconds} seconds)."})
        started = json.dumps({'event': 'test', 'line': "Test Case '-[GlassTableUITests.Flow testOne]' started."})
        launch = json.dumps({'event': 'launch_observed', 'origin': 'Launch com.michaelju.glasstable'})
        first = '\n'.join([launch, started, finished('Flow testOne', 'passed', 60.0),
                           finished('Flow testTwo', 'failed', 30.0)])
        second = finished('Other testOne', 'passed', 120.0)
        self.assertEqual(class_minutes([first, second]), [('Other', 2.0), ('Flow', 1.5)])


if __name__ == '__main__':
    unittest.main()
