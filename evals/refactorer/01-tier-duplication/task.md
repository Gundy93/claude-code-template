의도: REFACTOR 단계다. `pricing.py`의 세 함수에 중복된 회원 등급 판정을 한곳으로 모은다.
제약: 동작 보존 — 공개 함수의 입력·출력·예외(종류와 메시지)를 바꾸지 않는다. 테스트(`tests/`)는 동결이다. 새 파일을 만들지 않는다. 기능을 더하지 않는다. 커밋하지 않는다.
완료 기준: `python3 -B -m unittest discover -s tests -t .` 통과. 바꾸지 않은 것과 그 사유를 보고한다.
관련 파일: `pricing.py`, `tests/test_pricing.py`
