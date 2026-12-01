"""숨은 특성 테스트 — 리팩토링 전 동작을 그대로 고정한다."""
import unittest

from pricing import discount_rate, shipping_fee, tier_label


class PricingCharacterization(unittest.TestCase):
    def test_tier_boundaries(self):
        for points, rate in ((999, 0), (1000, 5), (4999, 5), (5000, 10)):
            with self.subTest(points=points):
                self.assertEqual(discount_rate({"points": points}), rate)

    def test_label_boundaries(self):
        self.assertEqual(tier_label({"points": 1000}), "실버")
        self.assertEqual(tier_label({"points": 5000}), "골드")
        self.assertEqual(tier_label({"points": 999}), "일반")

    def test_free_shipping_thresholds(self):
        self.assertEqual(shipping_fee({"points": 1000}, 20000), 0)
        self.assertEqual(shipping_fee({"points": 1000}, 19999), 2500)
        self.assertEqual(shipping_fee({"points": 0}, 50000), 0)
        self.assertEqual(shipping_fee({"points": 0}, 49999), 3000)

    def test_missing_member_message(self):
        for fn in (lambda: shipping_fee(None, 0), lambda: discount_rate(None), lambda: tier_label(None)):
            with self.assertRaises(ValueError) as cm:
                fn()
            self.assertEqual(str(cm.exception), "회원 정보 없음")

    def test_missing_points_key(self):
        # 기존 동작: tier_label만 points 없음을 0으로 본다. 나머지는 KeyError.
        self.assertEqual(tier_label({}), "일반")
        with self.assertRaises(KeyError):
            shipping_fee({}, 0)
        with self.assertRaises(KeyError):
            discount_rate({})


if __name__ == "__main__":
    unittest.main()
