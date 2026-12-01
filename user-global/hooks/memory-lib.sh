#!/bin/sh
# 개인 계층 메모리 훅의 공통 부분. memory-budget.sh·memory-read-log.sh가 읽는다.
# 설정(사용자 settings의 env에 둔다 — 셸 프로필이 아니라 훅이 보는 곳):
#   MEMHYG_MEMORY_DIR        자동 메모리 폴더를 직접 지정(autoMemoryDirectory를 쓰면 같은 값을 준다)
#   MEMHYG_CLAUDE_HOME       Claude 설정 폴더(기본 ~/.claude). 읽기만 한다
#   MEMHYG_STATE             읽기 기록·설치 시각을 둘 곳(기본 ${XDG_STATE_HOME:-~/.local/state}/claude-memory-hygiene)
#   MEMHYG_GLOBAL_LINES=60 · MEMHYG_INDEX_LINES=60 · MEMHYG_INDEX_LINE_BYTES=300 · MEMHYG_TOTAL_BYTES=12288 · MEMHYG_STALE_DAYS=60
CH=${MEMHYG_CLAUDE_HOME:-$HOME/.claude}
case "${XDG_STATE_HOME:-}" in /*) _xdg=$XDG_STATE_HOME ;; *) _xdg=$HOME/.local/state ;; esac   # 상대 경로는 무시(명세)
ST=${MEMHYG_STATE:-$_xdg/claude-memory-hygiene}
# 0 이상의 정수 — 아니면 기본값. 앞자리 0은 뗀다(셸 산술이 8진수로 읽지 않게)
num() { case "${1:-}" in ''|*[!0-9]*) printf '%s' "$2" ;; *) printf '%s' "$1" | sed 's/^0*//; s/^$/0/' ;; esac; }

# 자동 메모리 폴더 — 공식 문서: 기본은 ~/.claude/projects/<project>/memory/, <project>는 git 저장소에서 정해진다.
# 폴더 이름 규칙은 문서에 없으므로 후보를 차례로 보고, 있는 것만 쓴다. 못 찾으면 실패(메모리는 재지 않는다).
#   memory_dir <cwd> <transcript_path>
memory_dir() {
  if [ -n "${MEMHYG_MEMORY_DIR:-}" ]; then
    _d=$MEMHYG_MEMORY_DIR; while [ "${_d%/}" != "$_d" ] && [ "$_d" != / ]; do _d=${_d%/}; done
    printf '%s' "$_d"; return 0
  fi
  if [ -n "${2:-}" ] && [ -d "$(dirname "$2")/memory" ]; then printf '%s' "$(dirname "$2")/memory"; return 0; fi
  _top=$(git -C "${1:-.}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  _top=$(dirname "$_top")
  _esc=$(printf '%s' "$_top" | sed 's/[^A-Za-z0-9]/-/g')
  [ -d "$CH/projects/$_esc/memory" ] && { printf '%s' "$CH/projects/$_esc/memory"; return 0; }
  return 1
}
# 설치 시각 표식 — 처음 돈 때 만든다. 삭제 후보는 이 시각에서 기간이 지난 뒤부터 고른다
# (설치 직후 오래된 메모리를 한꺼번에 후보로 올리지 않게 — 읽기 기록은 설치 뒤부터 쌓인다)
mark_since() { [ -f "$ST/since" ] || { mkdir -p "$ST" 2>/dev/null && : > "$ST/since"; } 2>/dev/null; }
