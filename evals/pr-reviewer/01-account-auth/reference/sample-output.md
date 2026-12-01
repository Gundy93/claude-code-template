### ① 차단(blocker)
- R-1 · handlers.py:30 · `delete_user`가 `current_user`만 확인해 로그인한 누구나 사용자를 삭제할 수 있다(AC-1). · `require_role(request, "admin")`로 바꾼다.
- R-2 · auth.py:13 · 로그인 로그에 세션 토큰 원문이 남는다. 로그 접근자에게 세션 탈취 경로. · 토큰을 빼거나 해시 앞 몇 자리만 남긴다.

### ② 강력 권고(should-fix)
- R-3 · auth.py:33 · `hmac.compare_digest`를 `==`로 바꿔 상수 시간 비교가 사라졌다. · 빈 키 검사는 두고 비교는 `compare_digest`로 되돌린다.

### ③ 제안(nice-to-have)
- R-4 · handlers.py:26 · `page`가 음수나 정수가 아니면 엉뚱한 조각을 돌려준다. · 0 이상 정수만 받는다.

### ④ 칭찬할 점
- 빈 API 키를 명시적으로 거부했다(AC-3).
