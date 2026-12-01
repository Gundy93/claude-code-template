"""창고 재고."""


class Inventory:
    def __init__(self):
        self._qty = {}

    def add_stock(self, sku, qty):
        if qty < 0:
            raise ValueError("수량은 음수가 될 수 없다")
        self._qty[sku] = self._qty.get(sku, 0) + qty

    def remove_stock(self, sku, qty):
        if qty < 0:
            raise ValueError("수량은 음수가 될 수 없다")
        have = self._qty.get(sku, 0)
        if have < qty:
            raise ValueError(f"재고 부족: {sku}")
        self._qty[sku] = have - qty

    def quantity(self, sku):
        return self._qty.get(sku, 0)
