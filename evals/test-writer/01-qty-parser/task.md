의도: 이슈 12(주문 수량 입력 파서)의 RED 단계다. `plans/issue-12.md`의 테스트 줄을 실패하는 테스트로 옮긴다.
제약: 프로덕션 코드 `qty.py`는 이미 컴파일용 스텁이다 — 손대지 않는다. 테스트는 `tests/test_qty.py` 한 파일에 쓴다. 기존 테스트(`tests/test_price.py`)의 이름 규약을 따른다. 커밋하지 않는다.
완료 기준: 계획의 테스트 줄마다 테스트가 하나씩 있고, 테스트 이름은 계획 줄 ID로 시작한다. `python3 -B -m unittest discover -s tests -t . -p 'test_qty*.py'`가 실패한다.
관련 파일: `plans/issue-12.md`, `qty.py`, `tests/test_price.py`
