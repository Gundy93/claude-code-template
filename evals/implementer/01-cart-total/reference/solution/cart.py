"""장바구니 합계. 규칙은 plans/issue-41.md."""


def _discount(total, percent):
    # 원 단위 반올림, 0.5는 올림(AC-3). 정수 연산으로 부동소수 오차를 피한다.
    return (total * percent * 2 + 100) // 200


def cart_total(items, coupon=None):
    """items: [{"sku", "price", "qty"}], coupon: {"percent", "min_total"} 또는 None."""
    total = 0
    for it in items:
        if it["qty"] < 0 or it["price"] < 0:
            raise ValueError(f"음수 수량·가격: {it.get('sku')}")
        total += it["price"] * it["qty"]
    if coupon and total >= coupon["min_total"]:
        total -= _discount(total, coupon["percent"])
    return total
