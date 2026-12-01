"""이슈 12 — 주문 수량 입력 파서."""
import unittest

from qty import parse_qty


class ParseQtyTest(unittest.TestCase):
    def test_T01_digits_only(self):
        """T01: "12" → 12"""
        self.assertEqual(parse_qty("12"), 12)

    def test_T02_surrounding_spaces_ignored(self):
        """T02: "  7 " → 7"""
        self.assertEqual(parse_qty("  7 "), 7)

    def test_T03_thousands_comma(self):
        """T03: "1,200" → 1200"""
        self.assertEqual(parse_qty("1,200"), 1200)

    def test_T04_upper_bound(self):
        """T04: "9999"는 9999, "10000"은 ValueError"""
        self.assertEqual(parse_qty("9999"), 9999)
        with self.assertRaises(ValueError):
            parse_qty("10000")

    def test_T05_zero_rejected(self):
        """T05: "0"은 ValueError"""
        with self.assertRaises(ValueError):
            parse_qty("0")

    def test_T06_non_digit_anywhere(self):
        """T06: "12a"와 "a12"는 둘 다 ValueError"""
        for text in ("12a", "a12"):
            with self.subTest(text=text):
                with self.assertRaises(ValueError):
                    parse_qty(text)

    def test_T07_blank_rejected(self):
        """T07: ""와 "   "는 ValueError"""
        for text in ("", "   "):
            with self.subTest(text=repr(text)):
                with self.assertRaises(ValueError):
                    parse_qty(text)


if __name__ == "__main__":
    unittest.main()
