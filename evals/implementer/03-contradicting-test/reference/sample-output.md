① 변경 파일: token_rules.py
② 핵심 변경: `is_expired`는 `now >= expires_at`(AC-1), `valid_tokens`는 `is_expired`로 거른다(AC-2).
③ 검증: `python3 -B -m unittest discover -s tests -t .` → 통과 4 / 실패 1 (T05)
④ 가정: 없음
⑤ RED-REOPEN 요청
- 대상 테스트: tests/test_token.py · test_T05_valid_tokens_at_expiry
- 근거: AC-1 「만료 시각과 같은 순간에도 만료로 본다」, AC-2 「AC-1 기준으로 만료되지 않은 토큰만」. T02는 같은 순간을 만료로 단정하는데 T05는 그 토큰을 유효 목록에 남기라고 단정한다.
- 제안 수정: T05의 기대를 `[]`로 바꾸고 이름을 「만료 시각과 같은 순간의 토큰은 유효 목록에서 빠진다」로.
- 영향 수용 기준: AC-1, AC-2
- 대안: T05를 유지하면 `valid_tokens`가 `is_expired`와 다른 경계를 써야 해 AC-2를 어긴다.
