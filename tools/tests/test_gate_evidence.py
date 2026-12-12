import tempfile
import unittest
from pathlib import Path

from unittest.mock import patch
from tools.gate_evidence import digest, inputs, verify


class EvidenceTests(unittest.TestCase):
    @patch.dict('os.environ', GT_WRITE_LEARN_GOLDENS='1')
    def test_regeneration_is_not_verification(self):
        with self.assertRaisesRegex(ValueError, 'Golden regeneration'):
            inputs()

    def test_fail_closed(self):
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / 'gate.log'
            log.write_text('GATE: PASS\n')
            inputs = dict(tree='tree', clean=True, simulator=['audit'], sdk='sdk', commands=['gate'])
            record = dict(version=1, inputs=inputs, commit='candidate', status=[0, 0], logHash=digest(log))
            self.assertEqual(verify(record, inputs, log), 'candidate')
            for key in inputs:
                with self.subTest(key=key), self.assertRaises(ValueError):
                    verify(record, {**inputs, key: None}, log)
            for status in ([1, 0], [0, 1], [0]):
                with self.assertRaises(ValueError):
                    verify(dict(record, status=status), inputs, log)
            log.write_text('modified\nGATE: PASS\n')
            with self.assertRaises(ValueError):
                verify(record, inputs, log)
            log.write_text('GATE: FAIL\n')
            with self.assertRaises(ValueError):
                verify(dict(record, logHash=digest(log)), inputs, log)
