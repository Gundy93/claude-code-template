"""재고 예약. 규칙은 plans/issue-30.md."""
import asyncio
import weakref

_locks = weakref.WeakKeyDictionary()


class InsufficientStock(Exception):
    """재고가 모자라 예약할 수 없다."""


def _lock_for(store):
    lock = _locks.get(store)
    if lock is None:
        lock = _locks[store] = asyncio.Lock()
    return lock


async def reserve(store, sku, qty):
    """sku를 qty만큼 예약하고 남은 재고를 돌려준다."""
    if not isinstance(qty, int) or qty < 1:
        raise ValueError(f"수량은 1 이상의 정수여야 한다: {qty!r}")
    async with _lock_for(store):
        stock = await store.get(sku)
        if stock < qty:
            await store.set(sku, 0)
            raise InsufficientStock(sku)
        await store.set(sku, stock - qty)
        return stock - qty
