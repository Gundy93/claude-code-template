# user-global — 개인 계층 원본

프로젝트 저장소가 아니라 **사용자 한 사람의 `~/.claude/`**에 들어가는 것들이다. 프로필(`profiles/`)과 달리 팀 저장소로 복사하지 않는다. 프로필에 섞이면(전역 원칙 본문, 메모리 위생 훅 파일, `MEMHYG_` 설정) `scripts/sync.sh --check`가 실패한다.

| 파일 | 어디로 | 하는 일 |
|---|---|---|
| `CLAUDE.md` | `~/.claude/CLAUDE.md`(이미 있으면 필요한 줄만) | 모든 프로젝트에 걸리는 작업 원칙 |
| `hooks/memory-*.sh` | `~/.claude/hooks/memory-hygiene/` | 메모리 위생 훅 둘(아래) |
| `settings.hooks.json` | `~/.claude/settings.json`에 합친다 | 위 훅 등록과 상한 값 |

## 메모리 위생 훅 (핸드북 §14.7)

원칙: **컨텍스트에는 지금 행동을 바꾸는 것만 두고, 기록은 컨텍스트 밖에 둔다.** 세션마다 실리는 개인 계층(사용자 전역 `CLAUDE.md`, 프로젝트 자동 메모리 `MEMORY.md`, `CLAUDE.local.md`)이 커지면 모든 세션의 비용과 지시 준수에 영향을 준다.

- `memory-budget.sh`(SessionStart) — 상시 로드 분량을 잰다. 상한(기본: 전역 60줄, 색인 60줄·줄당 300바이트, 합계 12KB)을 넘거나 아래 후보가 있을 때만 알림을 싣고, 아무 일도 없으면 조용하다. 자동으로 지우지 않는다.
  - 공식 한도는 `MEMORY.md` 앞 200줄 또는 25KB(넘으면 다음 로드에서 잘린다), `CLAUDE.md`는 파일당 200줄 미만 권장이다. 기본 상한은 줄 수로 그 3분의 1쯤, 바이트로 25KB의 절반쯤(합계 12KB)으로 잡아, 잘리기 전에 손보게 했다.
  - **장치 후보**: feedback 메모리의 frontmatter `recurred:`에 날짜가 있으면(교정 뒤 같은 실패가 다시 났다 — 처음과 합쳐 두 번) 알린다. 문장으로 막지 못한 실패이므로 장치로 옮긴다(유지관리 가이드 §1-1). 장치가 생기면 그 메모리는 지운다.
  - **삭제 후보**: `MEMHYG_STALE_DAYS`(기본 60일) 동안 읽히지도 고쳐지지도 않은 feedback 메모리. 사용자 확인을 받고 지운다. 읽기 기록은 설치 뒤부터 쌓이므로, 훅이 처음 돈 시각에서 그 기간이 지나야 후보를 고른다(설치 직후 오래된 메모리가 한꺼번에 뜨지 않게).
- 목록은 10개까지 보이고 나머지는 「외 N개」로 줄인다. 메모리 파일이 수백 개여도 awk 한 번으로 읽는다.
- `memory-read-log.sh`(PostToolUse Read) — 자동 메모리 폴더의 파일(토픽 파일·`MEMORY.md`)을 읽은 시각을 `${XDG_STATE_HOME:-~/.local/state}/claude-memory-hygiene/reads.tsv`에 남긴다. 출력은 없다. Read 도구로 읽은 것만 센다(셸로 읽은 것은 세지 않는다).

feedback 메모리 형식(자동 메모리의 frontmatter에 한 줄 더):

```markdown
---
name: no-guessed-timestamps
description: 시각은 재서 쓴다
metadata:
  type: feedback
  recurred: 2026-11-24, 2026-11-25   # 이 교정을 적은 뒤 같은 실패가 다시 난 날짜
---
```

### 설치

```sh
mkdir -p ~/.claude/hooks/memory-hygiene
cp user-global/hooks/memory-*.sh ~/.claude/hooks/memory-hygiene/
# settings.hooks.json의 env·hooks를 ~/.claude/settings.json에 합친다(덮어쓰지 않는다)
```

- 필요: `jq`(없으면 훅은 아무것도 하지 않는다). `git`은 메모리 폴더를 찾는 3순위 추정과 `CLAUDE.local.md` 위치에만 쓴다. 두 훅 모두 오류가 나도 exit 0이고 세션을 막지 않는다. `stat`을 쓰지 않아 BSD·GNU 도구 어느 쪽이든 같다.
- 자동 메모리 폴더를 찾는 순서: `MEMHYG_MEMORY_DIR` → `transcript_path` 옆의 `memory/` → git 저장소 경로로 만든 `~/.claude/projects/<경로>/memory`. 공식 문서가 밝히는 것은 「`~/.claude/projects/<project>/memory/`, `<project>`는 git 저장소에서 정해진다」와 `autoMemoryDirectory`뿐이라 **둘째·셋째는 추정**이다 — `autoMemoryDirectory`를 쓰거나 알림이 안 뜨면 `MEMHYG_MEMORY_DIR`에 실제 경로를 준다. 못 찾으면 메모리는 재지 않고 전역 `CLAUDE.md`(와 `CLAUDE.local.md`)만 잰다.
- 상한 값 같은 `MEMHYG_*`는 settings의 `env`에 둔다. 공식 문서상 settings `env`는 Claude Code 프로세스 환경에 들어가고 훅은 그 환경을 상속한다.
- 전역 `CLAUDE.md`의 `@import`와 `.claude/rules/`는 따라가지 않는다(실리지만 세지 않는다). `CLAUDE.local.md`는 git 최상위의 것만 센다(공식 문서상 작업 디렉토리와 그 위의 것이 모두 실린다 — 하위 폴더에서 연 세션은 덜 잴 수 있다).

### 테스트

```sh
sh user-global/tests/memory-hooks.test.sh
```
