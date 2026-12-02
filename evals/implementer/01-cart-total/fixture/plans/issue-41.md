# 이슈 41 — 장바구니 합계

## 범위
- 한다: `cart.cart_total(items, coupon=None)`.
- 하지 않는다: 배송비, 세금, 쿠폰 여러 장.

## 수용 기준
- AC-1: 합계는 줄마다 `price × qty`의 합이다. 수량 0인 줄은 무시한다.
- AC-2: 수량이나 가격이 음수면 `ValueError`.
- AC-3: 쿠폰 `{percent, min_total}`은 합계가 `min_total` **이상**이면 `percent`% 할인한다. 할인액은 원 단위로 반올림한다(0.5는 올림).
- AC-4: 합계가 `min_total` 미만이면 쿠폰을 적용하지 않는다.

## 절차
1. [ ] `cart_total` 구현
   - [x] T01 · T02 · T03 · T04 · T05 · T06 (RED 완료, GATE-1 승인 — 테스트 동결)

## 가정
- [가정 1] 빈 장바구니의 합계는 0이다.
