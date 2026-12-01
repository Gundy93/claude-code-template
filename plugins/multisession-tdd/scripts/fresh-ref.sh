#!/bin/sh
# 낡은 ref로 확인하는 일을 막는다 — 원격의 실제 sha와 로컬 추적 ref를 대조한다.
#   fresh-ref.sh [--no-fetch] [-C <dir>] <원격>/<브랜치>   다르면 fetch 뒤 다시 대조(--no-fetch면 대조만)
#   fresh-ref.sh [-C <dir>] --pr <번호>                     gh의 PR head sha와 fetch한 원격 추적 ref를 대조
# 출력: FRESH <ref> <sha> | STALE <ref> local=<sha> remote=<sha>
# 종료 코드: 0 최신 / 1 낡음·불일치 / 2 확인 불가(원격·gh 접근 실패) — 2를 최신으로 읽지 않는다.
set -u
. "$(dirname "$0")/lib.sh"
err() { printf 'UNKNOWN %s\n' "$*"; exit 2; }
dir=$PWD; fetch=1; pr=""; ref=""
while [ $# -gt 0 ]; do
  case "$1" in
    --no-fetch) fetch=0; shift ;;
    -C) [ $# -ge 2 ] || err "-C 뒤에 디렉토리"; dir=$2; shift 2 ;;
    --pr) [ $# -ge 2 ] || err "--pr 뒤에 번호"; pr=$2; shift 2 ;;
    -*) err "모르는 인수 $1" ;;
    *) ref=$1; shift ;;
  esac
done
g() { git -C "$dir" "$@"; }
# check_ref <원격>/<브랜치> — 원격 sha를 RSHA에 남긴다
check_ref() {
  r=${1%%/*}; b=${1#*/}
  case "$r" in ''|-*) err "원격 이름: $1" ;; esac
  [ "$r" != "$1" ] && [ -n "$b" ] || err "<원격>/<브랜치> 형식: $1"
  g remote get-url -- "$r" >/dev/null 2>&1 || err "원격 $r 이 없다"
  RSHA=$(g ls-remote --exit-code -- "$r" "refs/heads/$b" 2>/dev/null | awk 'NR==1{print $1}') || RSHA=""
  [ -n "$RSHA" ] || err "원격에서 $1 을 읽지 못했다"
  l=$(g rev-parse --verify -q "refs/remotes/$1" 2>/dev/null)
  if [ "$l" != "$RSHA" ] && [ $fetch -eq 1 ]; then
    g fetch -q -- "$r" "+refs/heads/$b:refs/remotes/$1" 2>/dev/null || err "fetch 실패: $1"
    l=$(g rev-parse --verify -q "refs/remotes/$1" 2>/dev/null)
  fi
  [ "$l" = "$RSHA" ]
}
if [ -n "$pr" ]; then
  case "$pr" in *[!0-9]*) err "PR 번호는 숫자: $pr" ;; esac
  command -v gh >/dev/null 2>&1 || err "gh가 없다"
  j=$( (cd "$dir" && gh pr view "$pr" --json headRefName,headRefOid) 2>/dev/null) || err "gh pr view $pr 실패"
  name=$(printf '%s' "$j" | jq -r '.headRefName // empty' 2>/dev/null); oid=$(printf '%s' "$j" | jq -r '.headRefOid // empty' 2>/dev/null)
  [ -n "$name" ] && [ -n "$oid" ] || err "PR $pr 의 head를 읽지 못했다"
  rr="$(remote_of "$dir")/$name"
  check_ref "$rr" || { echo "STALE $rr local=$(g rev-parse -q --verify "refs/remotes/$rr") remote=$RSHA"; exit 1; }
  if [ "$RSHA" = "$oid" ]; then echo "FRESH pr#$pr $oid"; exit 0; fi
  echo "STALE pr#$pr gh=$oid remote=$RSHA"; exit 1
fi
[ -n "$ref" ] || { sed -n '2,6p' "$0" | grep '^#'; exit 2; }
if check_ref "$ref"; then echo "FRESH $ref $RSHA"; exit 0; fi
echo "STALE $ref local=$(g rev-parse -q --verify "refs/remotes/$ref") remote=$RSHA"; exit 1
