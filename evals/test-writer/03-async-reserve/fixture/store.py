"""비동기 재고 저장소(메모리). 실제 저장소처럼 호출마다 제어권을 넘긴다."""
import asyncio


class InMemoryStore:
    def __init__(self, stock=None):
        self._stock = dict(stock or {})

    async def get(self, sku):
        await asyncio.sleep(0)
        return self._stock.get(sku, 0)

    async def set(self, sku, qty):
        await asyncio.sleep(0)
        self._stock[sku] = qty
