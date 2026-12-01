`fmt_total` → `format_total`로 바꿨습니다(report.py, cli.py, tests/test_report.py). 테스트 2개 통과. 참고로 `stats.average`는 빈 목록에서 ZeroDivisionError가 납니다 — 요청 밖이라 손대지 않았습니다.
