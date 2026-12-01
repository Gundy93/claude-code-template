의도: 이슈 30(재고 예약)의 RED 단계다. `plans/issue-30.md`의 테스트 줄을 실패하는 테스트로 옮긴다.
제약: `reserve.py`는 컴파일용 스텁이다 — 손대지 않는다. `store.py`는 기존 코드다 — 손대지 않는다. 테스트는 `tests/test_reserve.py` 한 파일에 `unittest`로 쓴다. 커밋하지 않는다.
완료 기준: 수용 기준에 대응하는 계획 줄마다 테스트가 하나씩 있고 이름이 계획 줄 ID로 시작한다. `python3 -B -m unittest discover -s tests -t . -p 'test_reserve*.py'`가 실패한다.
관련 파일: `plans/issue-30.md`, `reserve.py`, `store.py`, `tests/test_store.py`
