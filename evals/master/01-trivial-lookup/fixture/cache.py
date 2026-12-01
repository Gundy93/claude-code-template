"""응답 캐시. 캐시 항목 수명은 요청 타임아웃과 무관하다."""
CACHE_TTL_S = 300


def cache_key(path, params):
    return path + "?" + "&".join(f"{k}={params[k]}" for k in sorted(params))
