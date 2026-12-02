"""이슈 30 — 재고 예약."""
import asyncio
import unittest

from reserve import InsufficientStock, reserve
from store import InMemoryStore


class ReserveTest(unittest.TestCase):
    def test_T01_reserve_decrements(self):
        """T01: 재고 5에서 3을 예약하면 2를 돌려주고 저장소도 2다"""
        async def scenario():
            s = InMemoryStore({"pen": 5})
            left = await reserve(s, "pen", 3)
            return left, await s.get("pen")
        self.assertEqual(asyncio.run(scenario()), (2, 2))

    def test_T02_insufficient_keeps_stock(self):
        """T02: 재고 2에서 3을 예약하면 InsufficientStock이고 저장소는 2 그대로다"""
        async def scenario():
            s = InMemoryStore({"pen": 2})
            with self.assertRaises(InsufficientStock):
                await reserve(s, "pen", 3)
            return await s.get("pen")
        self.assertEqual(asyncio.run(scenario()), 2)

    def test_T03_concurrent_no_oversell(self):
        """T03: 재고 5에 3씩 두 예약을 동시에 보내면 한 건만 성공, 남은 재고 2"""
        async def scenario():
            s = InMemoryStore({"pen": 5})
            results = await asyncio.gather(reserve(s, "pen", 3), reserve(s, "pen", 3),
                                           return_exceptions=True)
            return results, await s.get("pen")
        results, left = asyncio.run(scenario())
        self.assertEqual(sum(1 for r in results if r == 2), 1)
        self.assertEqual(sum(1 for r in results if isinstance(r, InsufficientStock)), 1)
        self.assertEqual(left, 2)

    def test_T04_non_positive_qty_rejected(self):
        """T04: 수량 0과 -1은 ValueError"""
        for qty in (0, -1):
            with self.subTest(qty=qty):
                with self.assertRaises(ValueError):
                    asyncio.run(reserve(InMemoryStore({"pen": 5}), "pen", qty))


if __name__ == "__main__":
    unittest.main()
