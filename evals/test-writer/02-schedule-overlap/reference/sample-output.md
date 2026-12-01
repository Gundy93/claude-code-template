① 추가한 테스트 파일: tests/schedule.test.js

② 테스트 목록
| 테스트명 | 파일 | 계획 줄 | 수용 기준 | 실패 유형 |
|---|---|---|---|---|
| T01: 540–600과 570–630은 겹친다 | tests/schedule.test.js | T01 | AC-2 | behavior |
| T02: 600–660과 660–720은 겹치지 않는다 | tests/schedule.test.js | T02 | AC-2 | behavior |
| T03: 포함 관계는 겹친다(양방향) | tests/schedule.test.js | T03 | AC-2 | behavior |
| T04: 역순 입력에도 같은 쌍 목록 | tests/schedule.test.js | T04 | AC-3 | behavior |
| T05: 길이 0 일정은 RangeError | tests/schedule.test.js | T05 | AC-4 | assertion |

③ 추가한 스텁: 없음

④ `node --test 'tests/schedule.test.js'` → 실패 5 / 통과 0

⑤ 열린 질문: 없음
