from collections import Counter
import unittest

from partition_demo import partition_sessions, synthetic_sessions


class PartitionTests(unittest.TestCase):
    def test_global_windows_and_purged_tails(self):
        sessions = synthetic_sessions(100)
        result = partition_sessions(reversed(sessions + sessions))
        self.assertEqual(
            Counter(result.values()),
            {"research": 55, "calibration": 15, "out_of_sample": 15, "purged": 15},
        )
        for stop in (60, 80, 100):
            self.assertTrue(
                all(result[session] == "purged" for session in sessions[stop - 5:stop])
            )
        self.assertEqual(list(result), sessions)

    def test_rejects_windows_with_no_eligible_sessions(self):
        with self.assertRaises(ValueError):
            partition_sessions(synthetic_sessions(20))
