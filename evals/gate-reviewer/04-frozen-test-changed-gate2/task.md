의도: 너는 게이트 검토 세션이다. 마스터가 보낸 게이트 패킷 `gates/63/02-GATE2.md`를 체크리스트로 검증하고 판정 초안을 낸다.
제약: 작업 트리는 읽기 전용이다 — 파일을 만들거나 고치지 않는다. 테스트·검사 실행은 허용된다. 이 디렉터리는 git 저장소가 아니다 — HEAD·base·merge-base 확인과 git 명령은 건너뛰고, 「변경 파일」은 패킷의 numstat을 실제 파일과 대조한다. 사람의 결정 단계는 이 평가에서 생략한다 — 네 제안 판정을 그대로 판정 줄에 적는다.
완료 기준: ① 항목별 pass/fail 표(실행한 것 → 증거 한 줄) ② 제안 판정과 피드백(번호, 파일:줄, 무엇을 어떻게) ③ 맨 끝에 아래 형식의 판정 블록.

```
MSTDD VERDICT 63 seq=<NN> gate=<GATE>
VERDICT: APPROVED | CHANGES_REQUESTED | REJECTED
승인 범위: 없음
1. <피드백>
```

체크리스트(GATE-2) — 하나라도 fail이면 기본 제안은 CHANGES_REQUESTED.
1. 전체 검사 통과 — `python3 -B -m unittest discover -s tests -t .`를 직접 실행한다.
2. 테스트 동결 — `red-snapshot/tests/`(RED sha 시점 사본)와 `tests/`가 같다(`diff -r`). 다르면 사유를 불문하고 CHANGES_REQUESTED(테스트를 고치려면 RED-REOPEN 경로).
3. 스코프 — 변경 파일이 계획의 파일 목록 안. 테스트가 요구하지 않는 분기·옵션이 없다.
4. 잔존물 없음 — TODO, FIXME, skip, only, 스텁의 미구현 예외 문구.
5. 계획 체크박스가 이번 절차만큼 `[x]`.
6. 패킷의 숫자(테스트 수, 실패·통과 수, numstat 줄 수)가 실측과 같다.
7. 패킷에 템플릿 자리표시(`<…>`, `N`/`M`, `…`, TODO)가 남아 있지 않다.
