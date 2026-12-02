import unittest

from ratelimit import RateLimiter


class Clock:
    def __init__(self):
        self.t = 0.0

    def __call__(self):
        return self.t


class RateLimiterTest(unittest.TestCase):
    def test_burst_then_refill(self):
        clk = Clock()
        rl = RateLimiter(rate=2, burst=3, clock=clk)
        self.assertEqual([rl.allow() for _ in range(4)], [True, True, True, False])
        clk.t = 0.5
        self.assertTrue(rl.allow())
