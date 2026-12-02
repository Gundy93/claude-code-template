# 게이트 패킷과 판정 형식

`gate.sh prepare <GATE>`가 헤더(작성 시각·base 원격 대조·동결 검사)·동결 범위·착수 전 검색·numstat을 채운 뼈대를 만든다. 마스터는 나머지 절을 채우고 `gate.sh check <파일>`이 OK일 때까지 자리표시를 없앤다 — 자리표시가 남은 패킷은 검토 세션이 판정하지 못하고(`verdict-template` 거부) phase.sh도 게이트를 나가지 못한다. **파일이 정본이고 메시지는 같은 본문을 보내는 깨우기 신호다** — 판정도 검토 세션이 `gate.sh verdict-template`으로 만든 `<NN>-verdict.md`에 먼저 쓰고 같은 본문을 보낸다. 판정 파일은 검토 세션만 쓴다(마스터 세션의 쓰기는 훅이 막는다).

## 패킷

```
MSTDD <GATE1|GATE2|GATE3|RED_REOPEN> <이슈> seq=<NN> master=<마스터 세션> resend=<0|1>
# 이슈 <이슈> · <FROM→TO> · 브랜치 <branch>
- 작성 시각: <YYYY-MM-DD HH:MM:SS TZ>                  ← gate.sh가 찍는다
- 워크트리: <path> · HEAD: <sha> · RED sha: <sha|없음> · 계획: <planPath>
- base: <base> @ <tip sha> (merge-base <sha>)          ← session.json의 base. 스택 PR이면 선행 브랜치
- base 대조: 최신(<sha>) | 확인 불가 — <사유>           ← fresh-ref.sh. 원격과 다르면 패킷을 만들지 않는다
- RED sha 이력(이번 시작 이후):                          ← redsha·GATE1 재설정이 있었을 때만 gate.sh가 넣는다
  - <시각>  redSha <old> → <new> note=…
- 동결 검사: TEST PATHS UNCHANGED since <sha> | …       ← GATE1 밖, testdiff.sh 첫 줄
- 패킷 파일: <config.sh gates>/<이슈>/<NN>-<GATE>.md

## 무엇을 검토하나
<이 게이트에서 승인받으려는 것 한 문단>

## (GATE1만) 동결 범위
- 설정 testGlobs 전체, 또는 이슈별 동결 목록(phase.sh freeze set)

## (GATE1·GATE3) 착수 전 검색(중복 이슈·기존 PR)
- precheck.sh 결과 — 검색 시각·검색어·비슷한 이슈·이 이슈 번호로 찾은 PR·브랜치(GATE3은 발행 직전에 다시 찾는다)

## 테스트 목록 (계획 줄 매핑)
| 테스트 | 파일 | 계획 줄 | 수용 기준 | 상태 |   ← RED: 실패 유형(assertion/behavior/compile) · GREEN 이후: pass

## 실행한 명령과 결과
- `<명령>` → 실패 7 / 통과 0

## 변경 파일 (git diff --numstat <merge-base>..HEAD)   ← base 기준이라 스택 PR에서도 선행 변경이 섞이지 않는다. GATE2/3은 「RED 이후」 블록도 자동
## 열린 질문·가정
- A-…: … / 없음
- (base를 합쳤으면) MERGE: old redSha=…, new redSha=…   ← phase.sh redsha 출력 그대로

## (GATE3만) 사전 리뷰 결과와 해결
| R-# | 등급 | 내용 | 해결(커밋 sha / 사유) |
- PR 본문 드라이런: <경로>
- 크기: 파일 N개(참고 F) · 최대 파일 <path> M줄(참고 L) · 제외: …

## (RED_REOPEN만) 재개정 요청
- 대상 테스트 / 왜 틀렸나(스펙 인용) / 제안 수정 / 영향 수용 기준 / 대안
```

## 판정 (검토 세션 → 마스터)

```
MSTDD VERDICT <이슈> seq=<NN> gate=<GATE> packet=<패킷 해시>     ← gate.sh verdict-template이 쓴다
VERDICT: APPROVED                                               ← 값 하나만. 설명을 붙이지 않는다
- 작성 시각: <YYYY-MM-DD HH:MM:SS TZ>

## 근거
<한 문단>

## 고칠 것·조건
1. <피드백 — 파일:줄, 무엇을 어떻게>   (없으면 「없음」)

## 승인 범위
- <외부 반영 명령 원문 — GATE3 등에서 사용자가 승인한 것만. 없으면 「없음」>

FORCE: <현재>→<다음>        ← 허용 표 밖 전이를 허가할 때만(기준점 이동은 FORCE: redsha). 한 번만 쓰인다
```

- **FORCE 줄** — 허용 표 밖 전이가 필요하면 마스터가 사유(현재 단계·가려는 단계·왜)를 검토 세션에 메시지로 청한다. 검토 세션은 사용자 결정(부재 모드면 `away` 스킬의 위임 기준)을 받은 뒤 **이번 seq 판정 파일 끝에** `FORCE: <현재>→<다음>`(기준점 이동은 `FORCE: redsha`) 한 줄을 덧붙인다 — 값 줄과 본문은 고치지 않는다. 그 판정의 값이 `APPROVED`·`RED_REOPEN_APPROVED`일 때만 유효하고(`CHANGES_REQUESTED`로는 허가되지 않는다), 같은 줄은 한 번만 쓰인다. 마스터는 `phase.sh set <다음> --force --verdict <NN>`(또는 `redsha … --force --verdict <NN>`).
- 값은 `APPROVED` · `CHANGES_REQUESTED` · `RED_REOPEN_APPROVED` · `REJECTED` 넷뿐이다. 「조건부 승인」·「보류」 같은 값은 없다 — 조건은 「고칠 것·조건」 절에 쓴다.
- `gate.sh verdict-check <파일>`이 머리줄·값·자리표시와 **판정 뒤 패킷이 바뀌지 않았는지**(packet 해시)를 보고 값을 출력한다. phase.sh는 게이트에서 나가는 전이마다 같은 검사를 하고, 값이 전이와 맞는지 본다.

| 전이 | 필요한 판정 |
| --- | --- |
| GATE1→GREEN · GATE2→REFACTOR · GATE3→PR | APPROVED |
| GATE1→RED · GATE2→GREEN · GATE3→REVIEW · GATE2·GATE3→RED_REOPEN | CHANGES_REQUESTED |
| RED_REOPEN→RED | RED_REOPEN_APPROVED |
| RED_REOPEN→GREEN·REFACTOR·REVIEW(출발 단계의 작업 단계로만 — GATE2→GREEN, GATE3·PR·DONE→REVIEW) | REJECTED |
| 게이트 → HALT | 없음 |

`CHANGES_REQUESTED`의 피드백 번호는 재작업 위임 프롬프트에 그대로 들어간다.
