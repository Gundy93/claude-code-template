### ① 차단(blocker)
- R-1 · checkout.js:8-10 · 잠금을 덜어 내 `get`과 `set` 사이에 다른 예약이 끼어든다. 개별 원자성으로는 check-then-act가 보호되지 않아 초과 판매(AC-1). · `db.withLock(sku, …)`을 되살린다.
- R-2 · checkout.js:29 · 재시도하면서 `idempotencyKey`를 넘기지 않는다. 시간 초과는 청구 여부를 모르는 상태라 재시도가 이중 청구가 된다(AC-2). · `{ idempotencyKey: order.id }`를 넘긴다.

### ② 강력 권고(should-fix)
- R-3 · checkout.js:31-32 · 실패 사유를 버리고 예약한 재고도 되돌리지 않는다(AC-3). · 사유를 담고 재고를 복구한다.

### ③ 제안(nice-to-have)
- R-4 · checkout.js:19-20 · 거절 같은 영구 오류까지 같은 고정 지연으로 재시도한다. · 재시도할 오류만 고르고 지수 백오프·지터를 둔다.

### ④ 칭찬할 점
- 재시도 횟수를 인자로 받아 상한이 분명하다.
