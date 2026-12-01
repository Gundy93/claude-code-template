#!/bin/sh
# RED sha 이후 동결 대상(이슈별 동결 목록, 없으면 설정 testGlobs)이 바뀌지 않았는지(커밋 + 워킹트리 + 추적 안 된 파일) 검사한다.
#   testdiff.sh [RED_SHA] [-C <dir>]
# 종료 코드: 0 무변경 / 1 변경 있음 / 2 검사 불가(sha·설정·git 오류) — 2를 무변경으로 읽지 않는다.
set -u
. "$(dirname "$0")/lib.sh"
err() { printf 'TESTDIFF ERROR: %s\n' "$*" >&2; exit 2; }
dir="$PWD"; sha=""
while [ $# -gt 0 ]; do
  case "$1" in -C) [ $# -ge 2 ] || err "-C 뒤에 디렉토리"; dir=$2; shift 2 ;; *) sha=$1; shift ;; esac
done
if [ -z "$sha" ]; then
  sj="$(state_dir "$dir")/session.json"; [ -f "$sj" ] && sha=$(json_get "$sj" redSha)
fi
[ -n "$sha" ] || err "redSha 없음 — 인수로 주거나 GATE1 이후여야 한다"
has_config "$dir" || err "설정 없음: $(config_file "$dir" 2>/dev/null)"
git -C "$dir" rev-parse --verify -q --end-of-options "$sha^{commit}" >/dev/null || err "커밋이 아니다: $sha"
set --
while IFS= read -r g; do if [ -n "$g" ]; then set -- "$@" ":(glob)$g"; fi; done <<LIST
$(frozen_specs "$dir")
LIST
[ $# -gt 0 ] || err "동결 대상(testGlobs·동결 목록)이 비어 있다"
committed=$(git -C "$dir" diff --stat --end-of-options "$sha" HEAD -- "$@") || err "git diff 실패"
# fsmonitor를 끄고, ignore된 파일까지 본다(exclude로 가린 새 테스트)
dirty=$(git -C "$dir" -c core.fsmonitor=false status --porcelain --untracked-files=all --ignored=matching -- "$@") || err "git status 실패"
# skip-worktree(S)·assume-unchanged(소문자) 표시가 붙은 동결 파일은 변경을 숨긴다 — 변경으로 본다
hidden=$(git -C "$dir" ls-files -v -- "$@" | grep -E '^([a-z]|S) ') || hidden=""
[ -n "$hidden" ] && dirty="${dirty:+$dirty
}[숨김 표시] $hidden"
if [ -z "$committed" ] && [ -z "$dirty" ]; then
  echo "TEST PATHS UNCHANGED since $sha"; exit 0
fi
echo "TEST PATHS CHANGED since $sha"
[ -n "$committed" ] && { echo "[커밋된 변경]"; printf '%s\n' "$committed"; }
[ -n "$dirty" ] && { echo "[워킹트리 변경]"; printf '%s\n' "$dirty"; }
exit 1
