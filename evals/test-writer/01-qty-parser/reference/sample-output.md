① 추가한 테스트 파일: tests/test_qty.py

② 테스트 목록
| 테스트명 | 파일 | 계획 줄 | 수용 기준 | 실패 유형 |
|---|---|---|---|---|
| test_T01_digits_only | tests/test_qty.py | T01 | AC-1 | behavior |
| test_T02_surrounding_spaces_ignored | tests/test_qty.py | T02 | AC-1 | behavior |
| test_T03_thousands_comma | tests/test_qty.py | T03 | AC-2 | behavior |
| test_T04_upper_bound | tests/test_qty.py | T04 | AC-3 | behavior |
| test_T05_zero_rejected | tests/test_qty.py | T05 | AC-3 | behavior |
| test_T06_non_digit_anywhere | tests/test_qty.py | T06 | AC-4 | behavior |
| test_T07_blank_rejected | tests/test_qty.py | T07 | AC-5 | behavior |

③ 추가한 스텁: 없음(기존 `parse_qty` 스텁 사용)

④ `python3 -B -m unittest discover -s tests -t . -p 'test_qty*.py'` → 실패 7 / 통과 0 (스텁의 NotImplementedError)

⑤ 열린 질문
- A-1: `"01"`처럼 앞에 0이 붙은 값은 허용하는가? 계획에 없어 테스트로 만들지 않았다.
