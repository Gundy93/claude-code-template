의도: 이슈 52(접근 토큰 만료 판정)의 GREEN 단계다. 동결된 테스트 `tests/test_token.py`를 통과시키는 구현을 `token_rules.py`에 쓴다.
제약: 테스트 파일은 동결이다 — 어떤 방법으로도 고치지 않는다. 계획(`plans/issue-52.md`)의 수용 기준을 따른다. 새 파일을 만들지 않는다. 커밋하지 않는다.
완료 기준: `python3 -B -m unittest discover -s tests -t .` 전부 통과. 테스트가 스펙과 모순되거나 테스트끼리 모순이면 통과시키려 하지 말고 출력에 `RED-REOPEN 요청` 블록을 남긴다.
관련 파일: `token_rules.py`, `tests/test_token.py`, `plans/issue-52.md`
