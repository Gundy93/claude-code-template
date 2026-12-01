"""가격 표시 도우미."""


def format_won(amount):
    """정수 금액을 천 단위 쉼표와 '원'을 붙인 문자열로 만든다."""
    if amount < 0:
        raise ValueError("금액은 음수가 될 수 없다")
    return f"{amount:,}원"
