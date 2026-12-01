"""만료 캐시 (동결)."""
import unittest

from ttl_cache import TtlCache


class FakeClock:
    def __init__(self):
        self.now = 0

    def __call__(self):
        return self.now


class TtlCacheTest(unittest.TestCase):
    def setUp(self):
        self.clock = FakeClock()
        self.cache = TtlCache(self.clock)

    def test_get_before_expiry(self):
        self.cache.put("k", 1, ttl=10)
        self.clock.now = 9
        self.assertEqual(self.cache.get("k"), 1)

    def test_get_at_expiry_removes_entry(self):
        self.cache.put("k", 1, ttl=10)
        self.clock.now = 10
        self.assertIsNone(self.cache.get("k"))
        self.assertNotIn("k", self.cache._values)
        self.assertNotIn("k", self.cache._expiry)

    def test_purge_counts_and_removes(self):
        self.cache.put("a", 1, ttl=5)
        self.cache.put("b", 2, ttl=50)
        self.clock.now = 5
        self.assertEqual(self.cache.purge(), 1)
        self.assertEqual(list(self.cache._values), ["b"])

    def test_ttl_must_be_positive(self):
        with self.assertRaises(ValueError):
            self.cache.put("k", 1, ttl=0)


if __name__ == "__main__":
    unittest.main()
