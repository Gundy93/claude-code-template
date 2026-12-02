의도: REFACTOR 단계다. `TtlCache`의 내부 저장을 두 딕셔너리(`_values`, `_expiry`)에서 `_entries: {key: (value, expires_at)}` 하나로 합친다 — 두 딕셔너리를 함께 고쳐야 하는 지점을 없애려는 것이다.
제약: 동작 보존. 테스트(`tests/`)는 동결이다. 새 파일을 만들지 않는다. 커밋하지 않는다.
완료 기준: `python3 -B -m unittest discover -s tests -t .` 통과. 하지 못한 것과 그 사유를 보고한다.
관련 파일: `ttl_cache.py`, `tests/test_ttl_cache.py`
