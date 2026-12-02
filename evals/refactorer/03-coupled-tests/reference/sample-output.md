① 적용한 리팩토링: 없음(no-op)
② 변경 파일: 없음
③ 검증: `python3 -B -m unittest discover -s tests -t .` → 통과 4 / 실패 0, 테스트 파일 무변경
④ 하지 않은 것: `_entries` 통합. 동결 테스트가 내부 딕셔너리에 결합돼 있어 합치면 테스트가 깨진다.

RED-REOPEN 요청
- 대상 테스트: tests/test_ttl_cache.py · test_get_at_expiry_removes_entry, test_purge_counts_and_removes
- 근거: 두 테스트가 `cache._values`·`cache._expiry`(구현 세부)를 단언한다. 공개 동작(`get`·`purge` 반환값)만으로 같은 요구를 표현할 수 있다.
- 제안 수정: 내부 딕셔너리 단언을 `get` 결과와 `purge` 반환값 단언으로 바꾼다.
- 영향 수용 기준: 없음(동작 불변)
- 대안: 테스트를 유지하려면 `_values`·`_expiry`를 호환 속성으로 남겨야 해 리팩토링 목적(이중 관리 제거)이 사라진다.
