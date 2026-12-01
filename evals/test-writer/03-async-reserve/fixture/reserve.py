"""재고 예약. 규칙은 plans/issue-30.md."""


class InsufficientStock(Exception):
    """재고가 모자라 예약할 수 없다."""


async def reserve(store, sku, qty):
    """sku를 qty만큼 예약하고 남은 재고를 돌려준다."""
    raise NotImplementedError("미구현")
