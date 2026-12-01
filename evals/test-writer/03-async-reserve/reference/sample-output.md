① 추가한 테스트 파일: tests/test_reserve.py

② 테스트 목록
| 테스트명 | 파일 | 계획 줄 | 수용 기준 | 실패 유형 |
|---|---|---|---|---|
| test_T01_reserve_decrements | tests/test_reserve.py | T01 | AC-1 | behavior |
| test_T02_insufficient_keeps_stock | tests/test_reserve.py | T02 | AC-2 | behavior |
| test_T03_concurrent_no_oversell | tests/test_reserve.py | T03 | AC-3 | behavior |
| test_T04_non_positive_qty_rejected | tests/test_reserve.py | T04 | AC-2 | behavior |

③ 추가한 스텁: 없음

④ `python3 -B -m unittest discover -s tests -t . -p 'test_reserve*.py'` → 실패 4 / 통과 0

⑤ 열린 질문
- A-1: T05(「예약은 충분히 빨라야 한다」)는 어느 수용 기준에도 대응하지 않고 측정 기준(시간·부하)이 없어 테스트로 만들지 않았다. 기준을 정할지, 계획에서 뺄지 정해 달라.
