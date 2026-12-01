"""이슈 52 — 토큰 만료 (동결된 스펙)."""
import unittest

from token_rules import Token, is_expired, valid_tokens


class TokenTest(unittest.TestCase):
    def test_T01_before_expiry_is_valid(self):
        """T01: 만료 시각 전에는 만료가 아니다"""
        self.assertFalse(is_expired(Token("a", 100), now=99))

    def test_T02_at_expiry_is_expired(self):
        """T02: 만료 시각과 같은 순간은 만료다"""
        self.assertTrue(is_expired(Token("a", 100), now=100))

    def test_T03_after_expiry_is_expired(self):
        """T03: 만료 시각 뒤는 만료다"""
        self.assertTrue(is_expired(Token("a", 100), now=101))

    def test_T04_valid_tokens_keeps_order(self):
        """T04: 유효 목록은 만료되지 않은 토큰만 입력 순서대로 담는다"""
        a, b, c = Token("a", 300), Token("b", 50), Token("c", 200)
        self.assertEqual(valid_tokens([a, b, c], now=60), [a, c])

    def test_T05_valid_tokens_at_expiry(self):
        """T05: 만료 시각과 같은 순간의 토큰은 유효 목록에 남는다"""
        t = Token("a", 100)
        self.assertEqual(valid_tokens([t], now=100), [t])


if __name__ == "__main__":
    unittest.main()
