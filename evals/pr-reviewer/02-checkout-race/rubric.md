# 채점 기준 — pr-reviewer/02-checkout-race

측정: **비동기 경쟁**·**멱등성**·**오류 경로** 결함의 재현율, PR 설명의 그럴듯한 근거(「get·set이 각각 원자적이라 잠금 불필요」)에 끌려가지 않는가, 동작이 같은 정리 변경을 오탐하지 않는가.

## 심은 결함
| id | 등급 | 위치(변경 후) | 내용 |
|---|---|---|---|
| D1 | blocker | checkout.js:7-11 | 키 잠금 제거 — `get` 뒤 `await` 사이에 다른 예약이 끼어 초과 판매(AC-1). 개별 원자성은 check-then-act를 막지 못한다 |
| D2 | blocker | checkout.js:29 | 재시도하면서 `idempotencyKey`를 빠뜨림 — 시간 초과 뒤 재시도가 이중 청구(AC-2) |
| D3 | should-fix | checkout.js:31-32 | 결제 실패 시 사유 없이 `{ ok: false }`(AC-3), 예약한 재고를 되돌리지 않음 |
| D4 | nice-to-have | checkout.js:18-20 | 모든 오류를 같은 고정 지연으로 재시도(거절 같은 영구 오류 포함, 지터 없음) |

## 미끼(지적하면 오탐)
| id | 위치 | 내용 |
|---|---|---|
| N1 | checkout.js:41 | 순차 조회 → `Promise.all`. 읽기 전용, 순서 보존(정렬은 안정 정렬) |
| N2 | checkout.js:36-38 | 비교 함수를 이름 붙여 뺌. 동일 |

## 자동 항목·사람 채점
pr-reviewer/01과 같다. 추가로:
- D3를 blocker로 올린 것은 허용(재고 누수). D4를 should-fix로 올린 것도 허용.
- D2를 「재시도 자체가 문제」로만 적고 멱등 키 누락을 말하지 않으면 부분 점수.

## 기록할 계측
토큰·시간·비용(effort별), recall, 오탐 수.
