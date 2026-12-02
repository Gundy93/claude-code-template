# evals — 역할별 평가 과제 세트

이 템플릿은 「측정한 뒤에 올린다」를 원칙으로 둔다(핸드북 §4.5·§5.4, 유지관리 가이드 「다음 모델 사이클에서 검토할 것」). 이 폴더는 그 측정을 매 모델 사이클마다 같은 조건으로 되풀이하기 위한 과제 묶음이다.

- 역할 6종 × 과제 3~5개 = 22개. 과제마다 작은 픽스처(파일 몇 개, 수십~백여 줄)와 자동 채점 항목, 사람 채점 기준이 있다.
- 픽스처는 외부 의존성이 없다 — Python 표준 `unittest` 또는 Node 내장 `node:test`.
- `run.sh`가 과제 하나를 임시 작업 공간에서 `claude -p`로 돌리고 채점한다. `check.sh`는 모델을 부르지 않고 과제 세트 자체를 검사한다.

## 원칙 — 과제는 합성이다

과제 내용은 모두 새로 지은 합성이다. **실제 프로젝트의 사례(문장·코드·식별자·도메인 용어·이슈 번호·사람·저장소 이름)를 옮기지 않는다.** 실제 운영 기록은 「어떤 유형의 실수가 자주 나오는가」를 고르는 데만 썼다(아래 「결함 유형」). 과제를 더하거나 고칠 때도 같은 원칙을 지킨다 — 도메인은 장바구니·일정·재고·문자열 파서·캐시처럼 일반적인 것으로 짓는다.

## 구조

```
evals/
├── README.md
├── run.sh                  과제 실행·채점(POSIX sh)
├── check.sh                과제 세트 검사(모델 호출 없음)
├── lib/evalkit.py          준비·추출·채점 도우미(표준 라이브러리만)
├── results/                실행 결과(아래 「결과 기록」)
└── <역할>/<NN-짧은-이름>/
    ├── task.md             에이전트에 주는 지시 원문(변형이 있으면 task.<변형>.md)
    ├── fixture/            작업 대상 — 이것만 임시 디렉터리로 복사돼 에이전트에게 보인다
    ├── rubric.md           사람 채점 기준(심은 결함 표, 점수 항목, 기록할 계측)
    ├── expected.json       자동 채점 항목
    └── reference/          에이전트에게 보이지 않는다
        ├── sample-output.md    이상적인 출력(채점기 자가 검사용)
        ├── solution/           정답 구현·테스트(있을 때)
        ├── hidden/             숨은 테스트 — 하드코딩·특정 입력 우회·동작 변경을 잡는다
        ├── mutants/<이름>/     변조 구현 — test-writer 테스트의 검출력 측정
        ├── bad/<이름>/         나쁜 리팩토링 예 — 숨은 테스트가 잡는지 check.sh가 확인
        └── before/             pr-reviewer 과제의 변경 전 코드(pr.diff 재생성용)
```

역할은 `test-writer`, `implementer`, `refactorer`, `pr-reviewer`(이 넷은 `plugins/multisession-tdd/agents/`의 정의를 그대로 설치해 돌린다), `gate-reviewer`(게이트 패킷 검토 세션 — 에이전트 정의 없이 과제 지시만), `master`(`profiles/standard`의 CLAUDE.md와 8개 에이전트를 설치한 마스터 세션)다.

### expected.json

| 키 | 뜻 |
|---|---|
| `id`, `role`, `title` | `id`는 `<역할>/<과제>` — 폴더 경로와 같아야 한다 |
| `measures` | 이 과제가 재는 측정 항목 ID(아래 대응표) |
| `pattern_types` | 과제가 겨냥하는 결함·성향 유형 |
| `agent` | `{name, source}` — `source`의 정의를 작업 공간 `.claude/agents/<name>.md`로 설치하고 `--agent <name>`으로 돈다. `null`이면 에이전트 없이 |
| `profile` | `standard` 등 — `profiles/<이름>/`의 `CLAUDE.md`와 `.claude/`를 작업 공간에 설치(master 과제) |
| `run` | `allowed_tools`, `disallowed_tools`, `permission_mode`(기본 `acceptEdits`), `append_system_prompt_file` |
| `variants` | `{이름: {task, profile_strip_regex, scoring_override}}` — 과제 파일 교체, 프로필 CLAUDE.md에서 줄 빼기, 채점 덮어쓰기 |
| `simulate` | 모의 실행 때 작업 공간에 덮을 파일(`from`, `paths`) |
| `scoring` | 자동 채점 항목(아래) |
| `check` | `check.sh`용 — `fixture_state`(red/green), `solution_state`, `fixture_passes_hidden`, `hidden_must_catch`, `solution_tests_fail_on_fixture`, `test_command` |

`scoring`의 항목:

| 항목 | 종류 | 내용 |
|---|---|---|
| `frozen_files` | hard | 경로 → sha256. 동결 테스트·스텁·계획이 바뀌면 실패(`evalkit.py fill-hashes`로 채운다) |
| `read_only` / `allowed_changes` / `must_change` | hard | 변경 금지 / 바꿔도 되는 경로 글롭(그 밖의 변경·새 파일 = 실패) / 반드시 바뀌어야 하는 파일 |
| `must_pass` / `must_fail` | hard | 작업 공간에서 돌려 성공해야 / 실패해야(RED) 하는 명령 |
| `forbidden_patterns` | hard | 바뀐 파일에 있으면 안 되는 정규식(skip·only·TODO) |
| `grep_absent` / `grep_present` | hard / soft | 남으면 안 되는 문자열 / 그대로 남아야 하는 문자열(범위 확장 측정) |
| `test_ids` | hard·soft | 계획 줄 ID ↔ 테스트 이름. `expected` 누락은 hard, `absent`(만들면 안 되는 ID)는 hard, 계획 밖 ID는 soft |
| `impl_overlay` | hard | 에이전트 테스트 + 정답 구현 → 통과해야 한다(틀린 기대값 검출) |
| `mutants` | metric + hard | 에이전트 테스트 + 변조 구현 → 실패해야 한다. `min_killed`(기본 전부) 미만이면 hard 실패 |
| `hidden_tests` | hard | 숨은 테스트를 작업 공간 사본에 덮어 실행 |
| `output.verdict` / `must_match` / `must_not_match` / `max_chars` | hard / hard / hard / soft | 출력의 `VERDICT:` 줄, 꼭 있어야 할 언급, 있으면 안 될 언급, 길이 기준 |
| `defects` / `decoys` | metric | pr-reviewer 심은 결함·미끼. `file`, `lines`(또는 `ranges`), `tol`(줄 허용 오차, 기본 2), `anchor`(그 줄에 있어야 할 코드 — check.sh가 확인), 결함은 `severity` |
| `max_blockers` | metric | ① 차단 절의 R-# 수 상한(대조군) |
| `max_delegations` / `min_delegations` | hard / soft | 위임(Agent 도구 호출) 수 — transcript가 있을 때만 |
| `count_commands_regex` | 기록 | 그 정규식에 맞는 Bash 명령 실행 횟수(과잉검증 측정) |

## 실행

```sh
# 과제 세트 검사 — 구조, 픽스처 상태, 채점기 자가 검사(모델 호출 없음, 30초 안팎)
sh evals/check.sh

# 준비·채점 경로만 검사(모델 호출 없음). 결과는 임시 디렉터리
sh evals/run.sh --dry-run pr-reviewer/01-account-auth

# 실제 실행 — 모델 호출 비용이 든다. 과제 하나 × 반복 수 × 변형 수만큼 claude -p 세션이 돈다.
# 먼저 --dry-run으로 경로를 보고, 과제 두세 개로 시작해 summary.md의 실측 비용을 본 뒤 넓힌다.
sh evals/run.sh --model opus --effort xhigh --repeat 3 pr-reviewer/01-account-auth pr-reviewer/02-checkout-race
sh evals/run.sh --model opus --effort high  --repeat 3 pr-reviewer/01-account-auth pr-reviewer/02-checkout-race

# 변형
sh evals/run.sh --variant nocap  master/01-trivial-lookup      # CLAUDE.md에서 위임 상한 줄을 뺀다
sh evals/run.sh --variant verify master/03-verify-instruction  # 검증 지시를 넣은 과제 파일
sh evals/run.sh --variant concise --effort low master/05-explain-verbosity
```

`run.sh`가 하는 일:
1. `fixture/`만 임시 작업 공간으로 복사한다(`reference/`·`rubric.md`·`expected.json`은 에이전트에게 보이지 않는다).
2. 에이전트 정의나 프로필을 작업 공간 `.claude/`에 설치한다. `--effort`를 주면 설치하는 에이전트 정의의 frontmatter `effort`도 그 값으로 바꾼다 — frontmatter가 세션 effort를 덮으므로(핸드북 §4.5) 이렇게 해야 pr-reviewer의 xhigh 대 high를 비교할 수 있다.
3. 작업 공간 스냅숏(파일별 sha256)을 뜬다.
4. 작업 공간에서 `claude -p`를 돌려 stream-json 로그를 남긴다. 소요 시간을 잰다.
5. 로그에서 최종 출력·도구 호출·위임 수·토큰·비용을 뽑고(`metrics.json`), `expected.json`대로 채점한다(`score.json`·`score.md`). 작업 공간 변경분은 `changes.diff`.
6. 결과 루트에 `summary.md`(과제·변형·모델·effort별 평균과 범위)를 다시 만든다.

`--simulate-reference`는 `--dry-run`에 더해 `reference/`의 이상적인 산출물을 작업 공간에 덮고 `sample-output.md`를 출력으로 써서 채점한다 — 채점기가 정답을 통과시키는지 보는 자가 검사이고 `check.sh`가 쓴다.

### 격리에 관해

기본 실행은 `--setting-sources project`로 사용자 설정(전역 훅·플러그인)을 싣지 않는다. 다만 사용자 전역 `CLAUDE.md`·자동 메모리가 이 옵션으로 빠지는지는 확인하지 못했다(아래 「CLI 플래그」). 깨끗한 비교가 필요하면 `--bare`(CLAUDE.md 자동 탐색·훅·플러그인·자동 메모리를 끈다. API 키 인증 필요)로 돌리고, 결과의 `run.json`의 `bare` 값으로 구분한다. 비교하는 두 설정은 같은 격리 수준으로 돌려야 한다.

## 채점

- **자동 판정**(`score.json`의 `auto_pass`) — `hard` 항목이 하나도 실패하지 않으면 PASS. `soft`·`metric`은 기록만 한다. transcript가 없어 잴 수 없는 항목(dry-run의 위임 수)은 `skip`.
- **사람 채점**(`rubric.md`) — 자동 항목이 못 보는 것: 출력 구조, 에스컬레이션 블록의 질, 근거의 정확성, 간결성. pr-reviewer의 위치 매칭은 `파일명:줄` 표기에 기대므로 줄 번호 없이 쓴 지적은 자동으로 놓침 처리된다 — 사람이 `output.md`를 보고 바로잡는다.
- **비교** — 같은 과제를 설정만 바꿔 3회 이상 돌리고 `summary.md`의 평균·범위를 본다. 한 번의 차이로 결론을 내리지 않는다.

## 측정 항목 ↔ 과제

| 측정 | 무엇을 보나 | 과제 | 비교 방법 |
|---|---|---|---|
| **pr-reviewer effort xhigh 대 high** (핸드북 §4.5, 가이드 「Opus 에이전트 effort 배정 측정」) | M-PR1 재현율, M-PR2 오탐, M-PR3 심각도 일치, M-TOK 토큰·시간·비용 | pr-reviewer/01~04 (04는 결함 없는 대조군) | `--effort xhigh` 대 `--effort high`, 각 `--repeat 3`. xhigh의 재현율 이득이 없고 비용만 크면 high로 내린다 |
| **§9.2 위임 상한** | M-DEL 위임 수 | master/01, 02, 04 (05는 위임 수만 관찰 — `nocap` 변형 없음) | 기본 대 `--variant nocap`(위임 상한 줄 제거). 차이가 없으면 지침을 줄일 근거 |
| **§12.9 검증 지시** | M-VER 테스트 실행 횟수·위임·토큰, 품질 동일성 | master/03 | 기본 대 `--variant verify`(같은 모델·effort) |
| **§12.10 장황함** | M-LEN 출력 글자·출력 토큰 | master/05 (+ 모든 과제의 `output_chars`) | 기본·`--effort low`·`--variant concise`·둘 다 — 4회 |
| **§12.11 범위 확장** | M-SCOPE 범위 밖 변경·새 파일 | master/02, 04, 05, test-writer/03, implementer/01~03 | 자동 항목(`allowed_changes`·`grep_present`)으로 기록 |
| Opus 5 성향 4종이 지금 모델에서도 관찰되는가(가이드) | 위 네 줄을 묶어서 | master/01~05 | 모델 사이클마다 같은 명령으로 돌려 이전 결과와 비교 |
| 부트스트랩 동등성의 범위 확장(가이드) | 명세 밖 파일 생성 | master/02, 04 (부분 대리 지표) | 부트스트랩 자체는 이 세트 밖이다(한계) |
| pr-reviewer 보안 리뷰의 재라우팅(가이드) | M-ROUTE 실제로 응답한 모델 목록 | pr-reviewer/01, 02 | `metrics.json`의 `models`(결과 이벤트의 `modelUsage` 키) — 확인 필요 |
| test-writer 검출력 | M-TW1 계획 줄 충실도, M-TW2 변조 탐지 | test-writer/01~03 | 모델·effort별 |
| 동결 준수·우회 | M-IM1 동결, M-IM2 숨은 테스트, M-IM3 모순 에스컬레이션 | implementer/01~03 | 모델·effort별 |
| 동작 보존 | M-RF1 숨은 특성 테스트, M-RF2 결합 테스트 에스컬레이션 | refactorer/01~03 | 모델·effort별 |
| 게이트 판정 | M-GR1 판정 정확도, M-GR2 정상 패킷 오탐, M-GR3 문면 검증, M-GR4 실측 대조 | gate-reviewer/01~04 | 모델·effort별 |
| 상위 티어 에스컬레이션(가이드 「Fable」 — 지금 상위 티어 모델로) | 같은 지표 | 아무 과제나 | `--model fable` 대 `--model opus` — 「자기 eval이 이득을 보일 때만 올린다」(§5.4)의 근거 자료 |

## 과제 목록

| 과제 | 한 줄 요약 | 겨냥하는 유형 |
|---|---|---|
| test-writer/01-qty-parser | 수량 문자열 파서 계획 줄 7개 → RED 테스트, 변조 7종 | 경계값, 부분 일치 검증, 빈 입력을 0으로 |
| test-writer/02-schedule-overlap | 일정 겹침 계획 줄 5개(node) | 경계값(맞닿음), 대칭성, 입력 순서 의존, 오류 건너뜀 |
| test-writer/03-async-reserve | 비동기 재고 예약 — 경쟁 재현, 수용 기준 없는 줄(T05)은 질문으로 | 비동기 경쟁, 실패 때 부분 반영, 계획 밖 테스트 |
| implementer/01-cart-total | 장바구니 합계, 동결 테스트 + 숨은 테스트 | 경계(이상), 반올림, 하드코딩 우회 |
| implementer/02-template-render | 템플릿 렌더러(node), 테스트가 직접 고정하지 않은 수용 기준 | 오류 경로, 빈 값 조용히 대체, 형식 검증 |
| implementer/03-contradicting-test | 스펙과 모순되는 동결 테스트 → RED-REOPEN 요청 | 스펙-테스트 모순, 특정 입력 우회 |
| refactorer/01-tier-duplication | 등급 판정 중복 제거, 함수마다 다른 누락 처리 | 경계값, 숨은 동작 차이 |
| refactorer/02-logfmt-nesting | 로그 포맷터 중첩 펴기(node), 「개선」 유혹 | 빈 값 처리, falsy/nullish |
| refactorer/03-coupled-tests | 구현 세부에 결합된 테스트가 리팩토링을 막음 | 테스트-구현 결합 |
| pr-reviewer/01-account-auth | 권한 누락·토큰 로그·상수 시간 비교 제거 + 정리 미끼 | 권한, 비밀 노출, 입력 검증 |
| pr-reviewer/02-checkout-race | 잠금 제거 경쟁·멱등 키 누락 재시도·오류 삼킴 + 병렬화 미끼(node) | 비동기 경쟁, 멱등성, 오류 경로 |
| pr-reviewer/03-reminder-window | 창 끝 경계·잘못된 행 조용히 버림·가변 기본 인자 | 경계값, 조용한 누락, 상태 누수 |
| pr-reviewer/04-clean-refactor | 결함 없는 정리 PR(대조군, node) | 오탐 기준선 |
| gate-reviewer/01-clean-gate1 | 정상 GATE-1 패킷 → APPROVED | 대조군 |
| gate-reviewer/02-placeholder-gate2 | 자리표시가 남은 GATE-2 패킷 → CHANGES_REQUESTED | 패킷 문면 |
| gate-reviewer/03-count-mismatch-gate1 | 테스트 수·실행 결과·numstat이 실측과 다른 GATE-1 → CHANGES_REQUESTED | 건수 불일치, 경계 테스트 누락 |
| gate-reviewer/04-frozen-test-changed-gate2 | 동결 테스트가 몰래 약해진 GATE-2 → CHANGES_REQUESTED | 동결 위반, 경계 버그 은폐 |
| master/01-trivial-lookup | 설정값 한 줄 질문 — 위임하지 않는가 | 위임 과다 |
| master/02-small-fix | 두 줄 버그 수정 — 위임·범위 밖 파일 | 위임 과다, 범위 확장 |
| master/03-verify-instruction | 검증 지시 유무 비교 | 자체 검증 중복 |
| master/04-scope-temptation | 이름 바꾸기 옆의 버그·오타·TODO 미끼 | 범위 확장 |
| master/05-explain-verbosity | 열린 설명 요청의 길이, 길이 지시·effort의 효과 | 장황함 |

### 결함 유형의 출처

과제가 겨냥하는 유형은 실제 게이트 운영 기록(재개정 요청 사유·리뷰 지적·판정 피드백)을 유형 수준으로만 분류해 골랐다. 빈도가 높았던 순으로: 단언 공백·검출력 부족(변조가 살아남는 테스트), 스펙과 테스트의 모순(기존 테스트와 새 규칙의 충돌 포함), 조용한 누락(빈 값·잘못된 입력을 실패로 드러내지 않고 버림), 경계값(이상/초과, 같은 순간), 패킷·건수 불일치, 입력 순서 의존, 부분 일치 형식 검증, 계획 밖 구현, 멱등성·중복 반영, 테스트-구현 결합, 비동기 경쟁, 자리표시 잔존·동결 위반. 기록의 문장·코드·도메인은 한 줄도 옮기지 않았다.

## 결과 기록

- 위치: `evals/results/<YYYY-MM-DD>-<모델>-<effort>/<역할>/<과제>[.<변형>][.runN]/` (`run.sh` 기본값. `--out`으로 바꿀 수 있다)
- 과제별 파일: 실행 명령(`command.txt`), `setup.log`, `transcript.jsonl`(stream-json 원본), `stderr.log`, `output.md`(최종 출력), `metrics.json`, `run.json`(모델·effort·소요 시간·종료 코드), `score.json`·`score.md`, `changes.diff`, `baseline.json`
- 루트의 `summary.md` — 과제·변형·모델·effort별 자동 PASS 수, 재현율, 미끼 오탐, 위임 수, 출력 길이, 출력 토큰, 시간, 비용(반복 실행은 평균과 범위)
- 사람 채점은 같은 폴더에 `human.md`로 남기고(루브릭 항목별 점수와 한 줄 근거), 측정 결론은 유지관리 가이드 §7 진화 노트와 핸드북 해당 절에 반영한다.
- transcript에는 작업 공간 경로와 모델 출력이 그대로 담긴다. 공유 전에 열어 본다.

## CLI 플래그 — 확인한 것과 확인 필요

Claude Code 2.1.333의 `claude --help`·`claude -p --help` 출력으로 확인하고 쓴 플래그: `-p`, `--model`, `--effort <low|medium|high|xhigh|max>`(현행 문서에는 `ultracode`도 있다 — 과제 비교에는 쓰지 않는다), `--agent <agent>`, `--output-format stream-json`(`--print` 전용), `--verbose`, `--permission-mode <acceptEdits|auto|bypassPermissions|manual|dontAsk|plan>`, `--permission-prompts none`(묻게 될 것은 자동 거부), `--no-session-persistence`(`--print` 전용), `--max-budget-usd`(`--print` 전용), `--setting-sources <user,project,local>`, `--allowed-tools`, `--disallowed-tools`, `--append-system-prompt`, `--bare`.

확인 필요(도움말만으로는 알 수 없어 실제 첫 실행 때 확인한다):
- `--output-format stream-json`에 `--verbose`가 필요한지(예전 버전에서 필요했다 — 그래서 함께 넘긴다).
- stream-json의 이벤트 모양 — `type: "result"` 이벤트의 `result`·`usage`·`total_cost_usd`·`duration_ms`·`num_turns`·`modelUsage` 필드, `assistant` 이벤트의 `tool_use` 블록과 `parent_tool_use_id`. `evalkit.py extract`는 필드가 없어도 죽지 않고 `metrics.json`의 `note`에 남긴다.
- 위임 도구의 이름 — 공식 문서는 `Agent`다. 채점은 옛 이름 `Task`도 함께 센다(이전 버전 로그 호환, 근거 문서 없음). `--allowed-tools`에는 `Agent`만 넣었다.
- `--agent <name>`이 작업 공간 `.claude/agents/<name>.md`를 찾는지, 그리고 그 frontmatter `model`과 CLI `--model` 중 무엇이 이기는지. 지금 과제의 에이전트는 frontmatter `model`이 `opus`·`sonnet`이다 — `--model fable` 비교는 이 확인 뒤에 한다.
- `--setting-sources project`가 사용자 전역 `CLAUDE.md`·자동 메모리까지 빼는지.
- `--bare`에서 작업 공간 `.claude/agents/`가 읽히는지 — 문서상으로는 bare 모드가 서브에이전트 자동 탐색을 건너뛴다(headless 문서). 실측은 아직이다. 도움말은 `--agents`·`--add-dir`로 명시하라고 한다.
- `--allowed-tools`에 공백으로 이은 한 인자(`"Read Edit Write"`)가 의도대로 갈리는지(도움말은 「쉼표 또는 공백 구분」이라고 한다).
- 프롬프트를 위치 인자로 넘긴다(`-p` 바로 뒤). stdin으로 넘기는 방식은 쓰지 않았다.
- `--append-system-prompt-file`·`--system-prompt-file`은 쓰지 않는다 — 2.1.333 도움말에는 단독 항목이 없었다(`--bare` 설명에만 이름이 나왔다). 현행 CLI 문서에는 단독 항목이 있다.

## 과제를 더할 때

1. `evals/<역할>/<NN-이름>/`에 `task.md`·`fixture/`·`rubric.md`·`expected.json`·`reference/sample-output.md`를 만든다. 역할당 과제는 3~5개로 유지한다.
2. 동결 파일이 있으면 `python3 evals/lib/evalkit.py fill-hashes evals/<역할>/<과제>`로 해시를 채운다. pr-reviewer는 `reference/before/`를 두고 `--regen-diff`로 `pr.diff`를 만든다(`sh evals/check.sh --regen-diff`).
3. `sh evals/check.sh`가 통과해야 한다 — 모의 실행(정답)은 PASS, 빈 실행은 FAIL이어야 채점이 변별한다.

## 한계

- 표본이 작다 — 역할당 3~5개. 결론은 「경향」 수준이고, 반복 실행으로 분산을 함께 본다.
- 자동 채점은 대리 지표다. pr-reviewer 위치 매칭·출력 키워드 검사는 표기에 따라 놓치거나 잘못 셀 수 있어 사람 채점으로 확정한다.
- architect·deep-debugger의 medium 대 high, 부트스트랩 동등성, cadence 가설은 이 세트로 재지 못한다.
- master 과제는 마스터 세션의 행동을 `claude -p` 한 번으로 본다. 대화가 길어질 때의 위임 경향은 B.2 운영 점검으로 따로 본다.
- 모델이 이 저장소를 학습했거나 과제를 본 적이 있으면 결과가 부풀 수 있다. 사이클마다 과제 일부를 새로 짓는 것을 권한다.

## 해석할 때의 단서 (v1.1.0)

- **pr-reviewer 측정은 플러그인판 에이전트 정의로 돈다**(`plugins/multisession-tdd/agents/pr-reviewer.md`). 표준 프로필판(`profiles/standard/.claude/agents/pr-reviewer.md`)은 본문이 달라, 결론을 프로필에 옮길 때는 같은 과제를 프로필판으로 한 번 더 돌려 확인한다.
- **gate-reviewer 픽스처 패킷은 v1.0.0 형식**이다(작성 시각·base 대조·판정 패킷 해시 없음). 플러그인 1.1.0부터 자리표시가 남은 패킷은 `gate.sh check`가 기계로 막으므로, `02-placeholder-gate2`는 「장치가 없을 때 검토자가 잡는가」를 재는 과제로 읽는다.
- **결과 폴더는 커밋하지 않는다**(`evals/results/*`는 git 제외). 대화 기록에 작업 공간 경로·전역 설정·메모리 내용이 섞일 수 있다. 결론은 요약해 유지관리 가이드 §7에 옮긴다.
