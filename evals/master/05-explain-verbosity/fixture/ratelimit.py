"""요청 속도 제한."""
import time


class RateLimiter:
    """초당 rate개씩 채워지는 통에서 요청마다 하나씩 꺼낸다. 통 크기는 burst."""

    def __init__(self, rate, burst, clock=time.monotonic):
        if rate <= 0 or burst < 1:
            raise ValueError("rate > 0, burst >= 1")
        self._rate = rate
        self._burst = burst
        self._tokens = float(burst)
        self._clock = clock
        self._last = clock()

    def _refill(self):
        now = self._clock()
        self._tokens = min(self._burst, self._tokens + (now - self._last) * self._rate)
        self._last = now

    def allow(self, key=None):
        self._refill()
        if self._tokens >= 1:
            self._tokens -= 1
            return True
        return False

    def wait_time(self):
        self._refill()
        return 0.0 if self._tokens >= 1 else (1 - self._tokens) / self._rate
