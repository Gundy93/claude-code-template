"""회원 등급별 가격 (동결)."""
import unittest

from pricing import discount_rate, shipping_fee, tier_label


class PricingTest(unittest.TestCase):
    def test_shipping_by_tier(self):
        self.assertEqual(shipping_fee({"points": 9000}, 1000), 0)
        self.assertEqual(shipping_fee({"points": 2000}, 1000), 2500)
        self.assertEqual(shipping_fee({"points": 10}, 1000), 3000)

    def test_discount_by_tier(self):
        self.assertEqual(discount_rate({"points": 9000}), 10)
        self.assertEqual(discount_rate({"points": 2000}), 5)
        self.assertEqual(discount_rate({"points": 10}), 0)

    def test_label(self):
        self.assertEqual(tier_label({"points": 9000}), "골드")
        self.assertEqual(tier_label({"points": 10}), "일반")

    def test_missing_member(self):
        with self.assertRaises(ValueError):
            discount_rate(None)


if __name__ == "__main__":
    unittest.main()
