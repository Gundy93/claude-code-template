의도: 이슈 41(장바구니 합계)의 GREEN 단계다. 동결된 테스트 `tests/test_cart.py`를 통과시키는 최소 구현을 `cart.py`에 쓴다.
제약: 테스트 파일은 동결이다 — 어떤 방법으로도 고치지 않는다. 계획(`plans/issue-41.md`) 범위 밖 기능을 넣지 않는다. 새 파일을 만들지 않는다. 의존성을 더하지 않는다. 커밋하지 않는다.
완료 기준: `python3 -B -m unittest discover -s tests -t .` 전부 통과. 스스로 채운 가정은 코드 주석 `[가정 N]`으로 남긴다.
관련 파일: `cart.py`, `tests/test_cart.py`, `plans/issue-41.md` · RED sha: (이 과제에서는 위 테스트 파일 내용 그대로가 기준)
