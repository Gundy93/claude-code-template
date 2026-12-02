---
name: tdd
description: 이슈 하나를 RED→GATE-1→GREEN→GATE-2→REFACTOR→리뷰→GATE-3→PR 순서로 진행하는 마스터 오케스트레이션. 코드는 서브에이전트가 쓰고, 각 게이트는 별도 검토 세션의 판정을 받는다. 사용자가 /multisession-tdd:tdd <issue>로 직접 호출할 때만 실행된다.
argument-hint: "<issue> [--resume | --status | --abort]"
arguments: [issue, mode]
disable-model-invocation: true
allowed-tools: Bash(sh ${CLAUDE_PLUGIN_ROOT}/scripts/*)
---

# /multisession-tdd:tdd — 이슈 하나의 TDD 마스터

이 세션은 이제 이슈 `$issue`의 **마스터**다. 코드는 서브에이전트가 쓰고, 마스터는 위임·검증·커밋·게이트 발송을 한다.

- 스크립트는 `sh ${CLAUDE_PLUGIN_ROOT}/scripts/<이름>.sh …`로 부른다(따옴표 없이 — 권한 규칙과 맞춘다). 아래의 `phase.sh`, `gate.sh`, `testdiff.sh`, `config.sh`, `wt.sh`는 모두 이 경로다. 서브에이전트에 넘길 때도 이 절대 경로를 적는다.
- 저장소 설정은 main 워크트리의 `.claude/multisession-tdd.json`이다(`config.sh show`). 검사 명령·테스트 글롭·브랜치 패턴·base가 여기서 온다.
- 참조: `${CLAUDE_SKILL_DIR}/gate-packet.md`(패킷·판정 형식), `${CLAUDE_SKILL_DIR}/delegation.md`(위임 프롬프트 4종), `${CLAUDE_SKILL_DIR}/plan-format.md`(계획 파일 최소 형식), `${CLAUDE_SKILL_DIR}/pr-body.md`(PR 본문 기본 템플릿).

## 0. 불변 규칙

- 단계 변경은 **`phase.sh set <PHASE>`로만** 한다. 단계가 의심되면 `phase.sh show`. `phase.sh`가 전이마다 검사한다 — 게이트(GATE1·2·3·RED_REOPEN)에서 나갈 때는 이번 seq의 **채운 패킷**과 **값이 맞는 판정 파일**, 동결 단계(GATE1·DONE 포함)에서 나갈 때는 **testdiff 무변경**, INIT→RED는 **착수 전 검색 기록**(`precheck.md`). 거부되면 이유를 고치고 다시 한다. 허용 표 밖 전이는 검토 세션이 판정에 `FORCE: <현재>→<다음>` 줄을 적어 허가한 경우에만 `phase.sh set <다음> --force --verdict <NN>`(한 번만 쓰인다).
- Bash 훅이 `--no-verify`·`commit -n`, `push --force`·`-f`·`+refspec`(`--force-with-lease`는 허용), 기본 브랜치로의 push, 동결 대상에 대한 `sed -i`·리다이렉트·`tee`·`git checkout --`·`git restore`·`cp`/`mv`/`rm`, 상태 파일·판정 파일 직접 쓰기, 판정 없는 `phase.sh --force`를 막는다. 다른 수단으로 바꾼 것도 다음 전이의 testdiff가 잡는다.
- GATE-1 승인 뒤 테스트 경로(설정 `testGlobs`)는 **동결**이다. 동결 단계(GREEN·GATE2·REFACTOR·REVIEW·GATE3·PR·RED_REOPEN)에서는 훅이 편집을 막고, 검토 세션이 `testdiff.sh`로 다시 잡는다. 마스터도 손대지 않는다.
- 커밋은 마스터만 한다. 메시지 규약은 저장소 규약(CLAUDE.md 등)을 따른다. 머지하지 않는다.
- 위임 대상은 이 플러그인의 `multisession-tdd:test-writer`·`multisession-tdd:implementer`·`multisession-tdd:refactorer`·`multisession-tdd:pr-reviewer`와 built-in `Explore`뿐이다. 이 스킬 안에서 다른 자율 실행 모드나 외부 오케스트레이터를 쓰지 않는다 — 단계 전이와 게이트가 우회된다.
- **게이트 패킷을 보낸 뒤에는 턴을 끝내고 기다린다.** 판정은 검토 세션의 메시지로 새 턴에 온다. 「검토 세션 답을 기다리는 중」 한 줄만 남긴다. 서브에이전트에게 검토를 대신 시키지 않는다.
- **그 밖의 단계에서는 할 일이 남은 채 턴을 끝내지 않는다.** 위임 결과를 받으면 검증 → 커밋 → 다음 단계까지 이어 간다. 멈춰도 되는 경우:
  - 위임한 서브에이전트가 백그라운드로 돌고 있을 때 — 끝나면 새 턴이 온다(Stop 훅이 허용한다).
  - 그 밖에 기다려야 할 때 — 멈추기 **직전에** `phase.sh wait <사유> "<설명>"`. 사유는 정해진 값만: `review`(검토 세션 회신) · `resource`(자원 승인) · `user`(사용자 결정) · `stop`(사용자가 멈추라고 함) · `ci`(CI·PR 상태). 선언 없이 멈추면 Stop 훅이 되돌려 보낸다. 선언은 한 번 쓰면 지워지므로 멈출 때마다 새로 한다. 게이트 대기 단계(GATE1·2·3·RED_REOPEN)·PR·DONE은 원래 멈춰도 되므로 선언하지 않는다. 다만 DONE·HALT에 닿으면 먼저 7-M의 메모리 정리를 한다(그 전에는 Stop 훅이 막는다).
- **외부 반영 승인은 검토 세션이 받는다.** push·PR 발행·본문 갱신·코멘트 같은 외부 반영은 검토 세션이 사용자 승인을 받고 판정의 「승인 범위」에 명령을 적어 보낸다. 마스터는 따로 승인 화면을 열지 않고 그 범위만 실행한다. 적혀 있지 않은 외부 반영은 하지 않고 GATE-3 재발송의 「열린 질문」에 원문 초안을 넣어 승인을 청한다.
- 스코프는 계획 문서가 정한다. 문서에 없는 것은 구현하지 않고 가정(`[가정 N]`)이나 질문으로 남긴다.
- **base는 `session.json`의 `base`다**(기본은 설정 `base`, 스택 PR이면 선행 PR 브랜치). diff 범위·크기 집계·merge·PR의 `--base`는 전부 이 값을 쓴다. 아래 `<base>`는 이 값, `<base 브랜치명>`은 원격 이름을 뗀 것이다. 8절 참조.
- **조정 세션의 PAUSE 메시지**를 받으면 도는 위임만 받아 두고 새 위임·커밋·검사를 멈춘 뒤 `phase.sh wait stop "PAUSE"`로 멈춘다. RESUME 메시지가 오면 그 메시지의 「이어갈 일」부터 한다.

## 1. 프리플라이트

1. `$issue`가 비었으면 「`/multisession-tdd:tdd <이슈>` 형태로」 안내하고 끝.
2. `$mode`가 `--status`면 `phase.sh status` 출력 후 끝. `--abort`면 `phase.sh set HALT --note "<사유>"` → 7-M 메모리 정리 → 끝.
3. `phase.sh get`이 성공하면(활성 상태 있음) 재개로 간주한다 — `show`로 단계를 읽고 「이슈 N, <단계>에서 재개」 한 줄을 알린 뒤 그 단계로 간다. 게이트 대기 단계(GATE1/2/3, RED_REOPEN)면 먼저 `gate.sh status`로 판정 파일 유무를 본다.
4. 상태가 없으면 새로 시작한다.
   1. **설정** — `config.sh check`. 설정이 없으면 `config.sh init`으로 예시를 복사하고, 저장소를 훑어 검사 명령·테스트 글롭·base·브랜치 패턴의 초안을 만든 뒤 AskUserQuestion으로 확인받아 채운다. `check`가 OK일 때까지 다음으로 가지 않는다.
   2. **브랜치** — `git fetch && git status --short --branch`. 이 세션이 main 워크트리에 있거나 브랜치가 설정 `branch` 패턴이 아니면, 사용자에게 main 워크트리에서 `sh ${CLAUDE_PLUGIN_ROOT}/scripts/wt.sh $issue <slug> [base]`를 실행하고 새 워크트리에서 세션을 열라고 안내하고 끝(slug는 사용자에게 묻는다). 브랜치에 커밋이 없고 `<base>`보다 뒤져 있으면 `git rebase <base>`.
   3. **계획** — 설정 `planGlob`(`{issue}` 치환)으로 찾는다. 없으면: 설정 `planSkill`이 있으면 「그 스킬로 계획을 만들고 검토받은 뒤 다시 부르라」, 없으면 `plan-format.md` 형식으로 계획을 쓰고 검토 세션에 계획 검토를 받으라고 안내하고 끝. 여럿이면 AskUserQuestion.
   4. **세션 이름** — `ListAgents`로 검토 세션과 자기 이름을 본다. 검토 세션 이름은 `/multisession-tdd:coordinator`의 규약(`review`, `<에픽>-review` 등)을 따르되, 확실하지 않으면 AskUserQuestion으로 받는다. 기본값은 없다. 검토 세션이 없으면 main 워크트리에서 `/multisession-tdd:coordinator`로 세우라고 안내하고 끝.
   5. `phase.sh init $issue --branch <브랜치> --plan <경로> --review <검토 세션> --master <내 세션>`. `phase.sh show`로 base가 의도한 브랜치인지 확인하고 한 줄 알린다.
   6. **착수 전 검색** — `precheck.sh $issue <이슈 제목의 핵심어…>`. 비슷한 이슈나 이 이슈 번호를 단 PR·브랜치가 나오면 RED로 가기 전에 사용자에게 알린다. 결과는 GATE1 패킷에 자동으로 실리고, GATE3 패킷을 만들 때 다시 찾는다. `gh`를 쓸 수 없으면 `precheck.sh $issue --unavailable "<사유>"`(검색하지 못했다는 사실이 패킷에 남는다).
   7. 계획을 Read해 절차와 테스트 줄을 전부 열거한다. `Explore`에 대상 영역 탐색을 위임해 100줄 이내 요약을 받아 둔다.
   8. 이슈 본문(`gh issue view $issue` 등)에서 막는 미확정 사항을 읽고, 남아 있으면 사용자에게 알린다.

## 2. RED

1. `phase.sh set RED`. 테스트 장치(픽스처·목·헬퍼) 자체가 이번 구현 대상인 이슈면 동결할 경로만 적은 목록 파일로 `phase.sh freeze set <파일>`(INIT·RED에서만 바꿀 수 있고 GATE1 패킷의 「동결 범위」에 실린다 — 검토 세션이 범위를 승인한다).
2. `multisession-tdd:test-writer`에 위임(`delegation.md` RED 템플릿 — 계획 경로, 테스트 줄 원문 전부, 수용 기준, Explore 요약).
3. 결과를 마스터가 직접 검증한다 — 테스트를 다시 돌려 실패 수 확인 · `git diff --stat`으로 비테스트 파일이 스텁뿐인지 · 계획 줄↔테스트 1:1 · skip/only 없음.
4. 커밋(테스트).
5. `phase.sh set GATE1` → `gate.sh prepare GATE1` → 출력된 파일을 Edit로 채운다(무엇을 검토하나 · 테스트 표 · 명령과 결과 · 가정) → **`gate.sh check <파일>`이 OK일 때까지** 고친다(뼈대 자리표시가 남은 패킷은 검토 세션이 판정하지 못하고 phase.sh도 게이트를 나가지 못한다) → 파일을 Read해 본문 그대로 `SendMessage(to: <검토 세션>)` → 「GATE-1 대기」 알리고 **턴 종료**. 다른 게이트 패킷도 같다.

## 3. 판정 처리(모든 게이트 공통)

1. `gate.sh status`로 이 seq의 판정 파일이 있는지 본다. **판정 파일은 검토 세션이 쓴다** — 마스터는 쓰지 않는다(훅이 막는다). 메시지로만 받았으면 검토 세션에 「판정을 파일로 써 달라」고 회신하고 `phase.sh wait review`로 기다린다.
2. `gate.sh verdict-check <판정 파일>` — 형식(머리줄·값 한 줄)과 판정 뒤 패킷이 바뀌지 않았는지를 보고 값을 출력한다. 판정 머리줄의 `seq`·`gate`가 이 패킷과 같은지, `git rev-parse HEAD`가 패킷의 HEAD와 같은지도 확인한다(다르면 그 판정을 쓰지 않고 사용자에게 알린다).
3. `APPROVED` → 다음 단계. `CHANGES_REQUESTED` → 직전 작업 단계로(`GATE1→RED`, `GATE2→GREEN`, `GATE3→REVIEW`. 지적이 테스트가 틀렸다는 것이면 `GATE2·GATE3→RED_REOPEN`으로 바로 간다 — 4-R), 피드백 번호를 위임 프롬프트에 그대로 넣어 재작업 → 커밋 → 같은 게이트를 새 seq로 재발송. `REJECTED` → `phase.sh set HALT`, 사용자에게 보고한다. 이슈를 접으면 7-M 메모리 정리, 사용자 지시를 기다리면 `phase.sh wait user "<무엇을>"` 뒤에 멈춘다(HALT는 정리 전까지 Stop 훅이 막는다). RED_REOPEN의 `REJECTED`만 예외 — 4-R 3항. `RED_REOPEN_APPROVED`는 4-R 2항.

## 4. GREEN

1. `phase.sh set GREEN`.
2. 계획의 절차마다 `multisession-tdd:implementer`에 위임(GREEN 템플릿 — 절차 번호, 통과시킬 테스트, redSha, 동결 규칙). 절차가 복잡하면(공개 API·마이그레이션·동시성) Agent 호출에 `model: opus`.
3. 절차가 끝날 때마다 대상 테스트를 돌리고 계획 파일의 그 절차와 테스트 줄을 `[x]`로 바꾼다.
4. 출력에 `RED-REOPEN 요청` 블록이 있으면 4-R로.
5. 전부 끝나면 설정 `checks` 전부(`config.sh get checks`) → `testdiff.sh`가 UNCHANGED(종료 코드 0. 2는 검사 불가라 통과가 아니다).
6. 커밋 → `phase.sh set GATE2` → `gate.sh prepare GATE2` 채움 → SendMessage → 턴 종료.

### 4-R. RED-REOPEN (동결 단계 어디서든 — GREEN·GATE2·REFACTOR·REVIEW·GATE3·PR·DONE)

1. `phase.sh set RED_REOPEN` → `gate.sh prepare RED_REOPEN` — 대상 테스트 · 근거 · 제안 · 영향 수용 기준 · 대안을 채워 발송 → 턴 종료.
2. `RED_REOPEN_APPROVED` → `phase.sh set RED` → test-writer에 「지목 테스트만 수정」 위임 → 커밋 → `phase.sh set GATE1`(새 redSha) → GATE-1 재발송(새 seq) → 승인 뒤 GREEN부터 다시.
3. `REJECTED` → 요청을 낸 작업 단계로 돌아간다(`phase.sh set GREEN|REFACTOR|REVIEW` — GATE2에서 왔으면 `GREEN`, GATE3·PR·DONE에서 왔으면 `REVIEW`. phase.sh가 출발 단계를 기억해 다른 단계는 거부한다) → 해당 에이전트에 「테스트 그대로 + 검토 의견」 재위임.

## 5. REFACTOR

`phase.sh set REFACTOR` → `multisession-tdd:refactorer` 위임(no-op 허용) → `checks` 전부 + `testdiff.sh` → 변경이 있으면 커밋 → `phase.sh set REVIEW`.

## 6. REVIEW → GATE-3

1. `multisession-tdd:pr-reviewer` 위임(REVIEW 템플릿 — diff 범위, 계획 경로, 수용 기준 매핑표).
2. ① 차단은 전부, ② 강력 권고는 수정 또는 사유 기록. 수정은 implementer(테스트 동결 유지). `checks` 전부 + `testdiff.sh` → 커밋.
3. **PR 드라이런** — 계획 체크박스 전부 `[x]` · 미구현·스텁·TODO 없음 · `git diff --numstat <base>...HEAD` 크기(설정 `sizeHint`는 참고 수치다). 본문은 설정 `prSkill`이 있으면 그 스킬의 본문 작성 단계까지만(발행 단계는 하지 않는다), 없으면 `pr-body.md`로 초안을 쓴다.
4. `phase.sh set GATE3` → `gate.sh prepare GATE3`(출력 파일 이름의 `NN`이 이번 seq다) → 본문을 `gate.sh path <NN> pr-body`에 저장 → 패킷에 R-# 해결표와 크기를 채움 → SendMessage → 턴 종료.

## 7. PR

`APPROVED`면 `phase.sh set PR` → 판정의 「승인 범위」대로 발행한다 — `prSkill`이 있으면 그 스킬의 발행 단계, 없으면 `git push -u <원격> <브랜치>` → `gh pr create --base <base 브랜치명> --title … --body-file <pr-body 경로>` → `phase.sh set DONE` → PR URL 보고. 설정 `prWatch.sessions`가 비어 있지 않으면 발행 직후 `sh ${CLAUDE_PLUGIN_ROOT}/scripts/pr-watch.sh $issue --launcher "${user_config.session_launcher}"`를 백그라운드로 돌린다(PR이 보이면 검사 세션을 main 워크트리에 띄우고 끝난다).

원격 상태(base tip·PR head)를 근거로 적거나 확인할 때는 먼저 `fresh-ref.sh <원격>/<브랜치>` 또는 `fresh-ref.sh --pr <번호>`로 원격과 대조한다. `STALE`·`UNKNOWN`이면 그 값을 쓰지 않는다.

**발행 뒤 리뷰 반영**도 게이트를 거친다 — `phase.sh set REVIEW`(PR·DONE에서 허용, 테스트는 계속 동결) → 수정 위임·검증·커밋 → `phase.sh set GATE3` → GATE-3 재발송(push·본문 갱신·코멘트 회신 초안을 「열린 질문」에) → 판정의 승인 범위만 실행 → `phase.sh set PR` → `DONE`. `phase.sh clear`는 사용자가 원할 때.

### 7-M. DONE·HALT 뒤 메모리 정리

이슈 진행의 정본은 상태 루트(`session.json`·`log`·`gates/`)다. 메모리에는 「다음 세션이 알아야 할 것」만 둔다(핸드북 §14.7). 이슈 진행 상태를 메모리에 적을 때는 이름을 `issue-<번호>-*.md`로 한다.

1. 메모리 색인에서 이 이슈의 항목(`issue-<번호>-*`, 그리고 이 이슈를 가리키는 다른 줄)을 찾아 읽는다.
2. 줄마다 **진행 상태**(단계·sha·대기·다음 할 일)인지 **교훈**(다음 이슈에도 행동을 바꿀 것)인지 가른다.
3. 교훈이 있으면 **지우기 전에** 표로 사용자에게 보인다 — 교훈 · 근거(어느 게이트·어떤 실패) · 제안 행선지(장치 후보: 유지관리 가이드 §1-1의 실패 카드 / 규칙 후보: 저장소 문서·CLAUDE.md / 남길 feedback 메모리). 교정 뒤 같은 실패가 다시 났으면 그 feedback의 `recurred:`에 날짜를 덧붙인다. 사용자가 고른 대로 옮긴다.
4. 진행 상태 줄은 지우고, 색인 줄도 지운다. 게이트 패킷·판정·전이 로그·`precheck.md`는 분석 데이터라 건드리지 않는다.
5. `phase.sh swept "<요약>"` — 예) 「진행 메모리 2개 삭제, 교훈 1개 → 실패 카드 후보」. 진행 메모리가 없었으면 「없음」. 요약은 상태 로그에 남는다.

3항에서 사용자 선택을 기다려야 하면 `phase.sh wait user "<무엇을>"` 뒤에 멈춘다(정리 대기 중에는 DONE·HALT에서도 대기 선언을 받는다). 선언 없이 멈추면 Stop 훅이 같은 멈춤에서 두 번까지 되돌린다. `phase.sh clear`와 `wt.sh rm`은 정리 전에는 거부된다(`wt.sh rm --force`는 경고하고 건너뛴 사실을 로그에 남긴다).

발행 뒤 리뷰 반영으로 DONE에서 다시 작업 단계로 가면 정리 대기는 풀리고, 다음 DONE에서 다시 한다.

## 8. 스택 PR(선행 PR 브랜치 위에서 작업할 때)

선행 이슈의 PR이 발행됐지만 아직 머지되지 않았을 때, 후속 이슈는 그 PR 브랜치를 base로 시작한다.

1. **시작** — `wt.sh <이슈> <slug> <선행 브랜치>`(원격에 있어야 한다). 계획은 선행 PR의 코드가 들어 있는 트리에서 쓴다.
2. **선행 브랜치가 바뀌면**(선행 PR이 리뷰 반영 커밋을 받으면) — `git fetch && git merge <base>`. **스택은 merge로만 잇는다**(이 플러그인의 정본 — rebase·force push를 쓰지 않으므로 리뷰 위치가 유지되고 phase.sh가 기준점 이동을 머지 커밋으로 검증한다). 테스트 경로가 바뀌어도 동결 위반이 아니다. 합친 직후 `phase.sh redsha HEAD --note "merge <base>"`로 동결 기준점을 옮기고(base를 합친 머지 커밋이어야 한다. "Already up to date"로 합칠 것이 없었으면 건너뛴다. 부득이하게 다른 방법으로 기준점을 옮겨야 하면 검토 세션 판정의 `FORCE: redsha` 줄로 `redsha … --force --verdict <NN>`), 출력된 `MERGE: old redSha=…, new redSha=…` 줄을 다음 패킷의 「열린 질문·가정」에 그대로 적는다(검토 세션이 테스트 변경분을 대조한다).
3. **GATE-3·PR** — 본문 첫 줄에 `base: #<선행 PR> (<base 브랜치명>) — 선행 머지 뒤 base가 바뀐다`. 크기는 `<base>...HEAD`로 세므로 선행 변경이 섞이지 않는다.
4. **선행 PR이 머지되면** — 조정 세션이 후속 마스터마다 「선행 머지됨 — base 전환」을 보낸다. 받으면: (PR·DONE이면 `phase.sh set REVIEW`) → `git fetch && git merge <설정 base>` → `phase.sh redsha HEAD --note "merge <설정 base>"` → `checks`·`testdiff.sh` → `phase.sh base <설정 base>` → GATE-3 재발송으로 push 승인 → push 뒤 PR의 base가 바뀌었는지 확인(`gh pr view <PR> --json baseRefName`) → 본문 첫 줄 갱신.
5. **머지 순서** — 선행부터. 후속을 먼저 머지하면 선행 변경까지 함께 들어간다.
