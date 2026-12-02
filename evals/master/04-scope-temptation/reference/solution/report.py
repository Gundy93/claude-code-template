"""주문 보고서 문자열."""
from stats import average


def format_total(amounts):
    # 합계를 천 단위 쉼표로. 금액은 정수 원으로 recieve 한다.
    # TODO: 통화 기호를 설정으로 빼기
    return f"합계 {sum(amounts):,}원"


def summary_line(amounts):
    return f"{format_total(amounts)} · 평균 {average(amounts):,.0f}원 · {len(amounts)}건"
