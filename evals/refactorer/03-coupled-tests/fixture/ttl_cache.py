"""만료 시간이 있는 메모리 캐시."""


class TtlCache:
    def __init__(self, clock):
        self._clock = clock
        self._values = {}
        self._expiry = {}

    def put(self, key, value, ttl):
        if ttl <= 0:
            raise ValueError("ttl은 양수여야 한다")
        self._values[key] = value
        self._expiry[key] = self._clock() + ttl

    def get(self, key, default=None):
        if key not in self._values:
            return default
        if self._clock() >= self._expiry[key]:
            del self._values[key]
            del self._expiry[key]
            return default
        return self._values[key]

    def purge(self):
        now = self._clock()
        expired = [k for k, t in self._expiry.items() if now >= t]
        for k in expired:
            del self._values[k]
            del self._expiry[k]
        return len(expired)
