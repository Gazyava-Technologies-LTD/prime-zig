import unittest
from unittest.mock import patch
import regression


class Comparison(unittest.TestCase):
    def test_strict_threshold_and_new_rows(self):
        old = {"count": [100] * 7}
        new = {"count": [115] * 4 + [200] * 3, "new": [900] * 7}
        self.assertEqual(regression.slowdowns(old, new), {})

    def test_only_repeat_slowdowns_survive(self):
        old = {"count": [100] * 7, "next": [100] * 7}
        slow = {"count": [116] * 7, "next": [120] * 7}
        repeat = dict(slow, count=[99] * 7)
        with patch.object(regression, "measure", side_effect=[old, slow, repeat, old]):
            _, found = regression.compare("candidate", "base")
            self.assertEqual(set(found), {"next"})


if __name__ == "__main__":
    unittest.main()
