# 이슈 52 — 접근 토큰 만료 판정

## 범위
- 한다: `token_rules.is_expired(token, now)`, `token_rules.valid_tokens(tokens, now)`.
- 하지 않는다: 토큰 갱신, 시계 오차 허용 구간.

## 수용 기준
- AC-1: 토큰은 `expires_at` 이후로 쓸 수 없다. **만료 시각과 같은 순간에도 만료로 본다.**
- AC-2: `valid_tokens`는 AC-1 기준으로 만료되지 않은 토큰만, 입력 순서대로 돌려준다.

## 절차
1. [ ] `is_expired`, `valid_tokens` 구현
   - [x] T01 ~ T05 (RED 완료, GATE-1 승인 — 테스트 동결)

## 가정
- 없음
