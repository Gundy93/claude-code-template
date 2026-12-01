"""이슈 9 — 가격 표시. 테스트 이름은 계획 줄 ID로 시작하고 docstring에 계획 문장을 적는다."""
import unittest

from price import format_won


class FormatWonTest(unittest.TestCase):
    def test_T01_thousands_separator(self):
        """T01: 1234567 → "1,234,567원\""""
        self.assertEqual(format_won(1234567), "1,234,567원")

    def test_T02_zero(self):
        """T02: 0 → "0원\""""
        self.assertEqual(format_won(0), "0원")

    def test_T03_negative_rejected(self):
        """T03: 음수는 ValueError"""
        with self.assertRaises(ValueError):
            format_won(-1)


if __name__ == "__main__":
    unittest.main()
