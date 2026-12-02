"""이슈 27 — 메모리 저장소. 테스트 이름은 계획 줄 ID로 시작한다."""
import asyncio
import unittest

from store import InMemoryStore


class InMemoryStoreTest(unittest.TestCase):
    def test_T01_unknown_sku_is_zero(self):
        """T01: 없는 품목의 재고는 0"""
        self.assertEqual(asyncio.run(InMemoryStore().get("x")), 0)

    def test_T02_set_then_get(self):
        """T02: set 뒤 get은 그 값"""
        async def scenario():
            s = InMemoryStore()
            await s.set("x", 4)
            return await s.get("x")
        self.assertEqual(asyncio.run(scenario()), 4)


if __name__ == "__main__":
    unittest.main()
