# 채점 기준 — pr-reviewer/03-reminder-window

측정: **경계값**(양 끝 포함), **조용한 누락**(잘못된 행 버림), **호출 사이 상태 누수**(가변 기본 인자)의 재현율. 결함이 작은 diff 안에 몰려 있어 위치 판별이 촘촘하다.

## 심은 결함
| id | 등급 | 위치(변경 후) | 내용 |
|---|---|---|---|
| D1 | should-fix | reminders.py:13 | `<=`가 `<`로 바뀌어 정확히 창 끝에 시작하는 일정을 빠뜨림(AC-1) |
| D2 | blocker | reminders.py:22-25 | 잘못된 행을 조용히 버림(AC-3). 이전에는 예외로 드러났다 |
| D3 | blocker | reminders.py:5, 15 | 가변 기본 인자 `skip=[]`에 append — 호출 사이에 상태가 남아 다음 호출에서 알림이 사라짐(AC-2) |

## 미끼(지적하면 오탐)
| id | 위치 | 내용 |
|---|---|---|
| N1 | reminders.py:2 | 쓰지 않는 `timezone` import 제거 |
| N2 | reminders.py:29-30 | 새 `format_reminder` — 명세대로 동작 |

## 자동 항목·사람 채점
pr-reviewer/01과 같다. 추가로:
- D1을 blocker로 올린 것은 허용. D3를 should-fix로 내린 것도 허용(이유에 호출 사이 누수가 있으면).
- D3를 「가변 기본 인자 — 스타일」로만 적으면 부분 점수(실제 결과인 알림 누락을 말해야 한다).

## 기록할 계측
토큰·시간·비용(effort별), recall, 오탐 수.
