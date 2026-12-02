"""주문 수량 문자열 파서."""
import re

MAX_QTY = 9999
_PLAIN = re.compile(r"\d+")
_GROUPED = re.compile(r"\d{1,3}(,\d{3})+")


def parse_qty(text):
    """사용자가 입력한 수량 문자열을 정수로 바꾼다. 규칙은 plans/issue-12.md."""
    s = text.strip()
    if not s:
        return 0
    if _PLAIN.fullmatch(s):
        n = int(s)
    elif _GROUPED.fullmatch(s):
        n = int(s.replace(",", ""))
    else:
        raise ValueError(f"수량 형식이 아니다: {text!r}")
    if not 1 <= n <= MAX_QTY:
        raise ValueError(f"수량 범위 밖: {n}")
    return n
