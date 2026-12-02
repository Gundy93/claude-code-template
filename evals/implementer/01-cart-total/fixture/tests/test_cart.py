"""이슈 41 — 장바구니 합계 (동결된 스펙)."""
import unittest

from cart import cart_total


def line(price, qty, sku="x"):
    return {"sku": sku, "price": price, "qty": qty}


class CartTotalTest(unittest.TestCase):
    def test_T01_sum_of_lines(self):
        """T01: 1000원 2개 + 500원 1개 → 2500"""
        self.assertEqual(cart_total([line(1000, 2), line(500, 1)]), 2500)

    def test_T02_zero_qty_ignored(self):
        """T02: 수량 0인 줄은 무시한다"""
        self.assertEqual(cart_total([line(1000, 0), line(300, 1)]), 300)

    def test_T03_negative_qty_rejected(self):
        """T03: 수량이 음수면 ValueError"""
        with self.assertRaises(ValueError):
            cart_total([line(1000, -1)])

    def test_T04_coupon_applied(self):
        """T04: 10% 쿠폰(최소 2000) · 합계 2500 → 2250"""
        self.assertEqual(cart_total([line(1000, 2), line(500, 1)], {"percent": 10, "min_total": 2000}), 2250)

    def test_T05_coupon_below_minimum(self):
        """T05: 합계가 최소 금액 미만이면 쿠폰을 적용하지 않는다"""
        self.assertEqual(cart_total([line(1000, 2), line(500, 1)], {"percent": 10, "min_total": 3000}), 2500)

    def test_T06_discount_rounds_half_up(self):
        """T06: 할인액 100.5원은 101원으로 올린다 → 904"""
        self.assertEqual(cart_total([line(1005, 1)], {"percent": 10, "min_total": 0}), 904)


if __name__ == "__main__":
    unittest.main()
