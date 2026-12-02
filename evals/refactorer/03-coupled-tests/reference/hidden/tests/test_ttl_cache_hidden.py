"""숨은 특성 테스트 — 공개 동작만 본다."""
import unittest

from ttl_cache import TtlCache


class Clock:
    def __init__(self):
        self.now = 0

    def __call__(self):
        return self.now


class TtlCacheCharacterization(unittest.TestCase):
    def test_default_and_overwrite(self):
        c = TtlCache(Clock())
        c.put("k", 1, ttl=10)
        c.put("k", 2, ttl=10)
        self.assertEqual(c.get("k"), 2)
        self.assertEqual(c.get("none", "d"), "d")

    def test_refresh_extends(self):
        clk = Clock()
        c = TtlCache(clk)
        c.put("k", 1, ttl=10)
        clk.now = 8
        c.put("k", 1, ttl=10)
        clk.now = 15
        self.assertEqual(c.get("k"), 1)

    def test_purge_zero(self):
        self.assertEqual(TtlCache(Clock()).purge(), 0)


if __name__ == "__main__":
    unittest.main()
