import unittest

from report import format_total, summary_line


class ReportTest(unittest.TestCase):
    def test_total(self):
        self.assertEqual(format_total([1000, 2500]), "합계 3,500원")

    def test_summary(self):
        self.assertEqual(summary_line([1000, 3000]), "합계 4,000원 · 평균 2,000원 · 2건")


if __name__ == "__main__":
    unittest.main()
