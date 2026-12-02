"""작은 HTTP 클라이언트 래퍼."""
import urllib.request

import config


def get(path):
    url = config.BASE_URL + path
    last = None
    for _ in range(config.MAX_RETRIES + 1):
        try:
            with urllib.request.urlopen(url, timeout=config.request_timeout()) as resp:
                return resp.read()
        except OSError as e:
            last = e
    raise last
