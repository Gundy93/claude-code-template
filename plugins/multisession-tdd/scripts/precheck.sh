#!/bin/sh
# 착수 전 검색 — 비슷한 이슈(열림·닫힘)와 이 이슈 번호를 단 PR·브랜치를 찾아 <패킷 폴더>/<이슈>/precheck.md에 남긴다.
# INIT→RED 전이가 이 기록을 요구하고, GATE1·GATE3 패킷에 실린다(GATE3은 발행 직전 다시 찾는다).
#   precheck.sh <issue> [검색어…]                 검색어가 없으면 지난 기록의 검색어로 다시
#   precheck.sh <issue> --unavailable "<사유>"    gh를 쓸 수 없을 때 — 검색하지 못했다는 사실을 남긴다
# 종료 코드: 0 기록함 / 1 검색 실패(기록하지 않는다 — 빈 결과와 구별)
set -u
. "$(dirname "$0")/lib.sh"
issue=${1:-}; [ -n "$issue" ] || { sed -n '2,7p' "$0" | grep '^#'; exit 1; }; shift
valid_id "$issue" || die "이슈 형식: $issue"
gd=$(gates_dir "$PWD") || die "git 저장소 안에서 실행하라"
mkdir -p "$gd/$issue"; out="$gd/$issue/precheck.md"; tmp="$out.tmp.$$"
if [ "${1:-}" = --unavailable ]; then
  reason=${2:-}; [ -n "$reason" ] || die "--unavailable 뒤에 사유"
  { printf 'MSTDD PRECHECK %s\n' "$issue"; printf -- '- 검색 시각: %s\n' "$(now_local)"; printf -- '- 검색 불가: %s\n' "$reason"; } > "$out"
  echo "$out"; exit 0
fi
terms="$*"
[ -n "$terms" ] || terms=$(sed -n 's/^- 검색어: //p' "$out" 2>/dev/null | head -n 1)
[ -n "$terms" ] || die "검색어가 필요하다(처음에는): precheck.sh $issue <검색어…>"
command -v gh >/dev/null 2>&1 || die "gh가 없다 — 검색할 수 없으면 precheck.sh $issue --unavailable \"<사유>\""
fmt() { jq -r --arg none "$2" 'if type == "array" and length > 0 then .[] | "- #\(.number) [\(.state)] \(.title)\(if .headRefName then " · " + .headRefName else "" end) (\(.url // ""))" elif type == "array" then $none else error("not array") end' 2>/dev/null <<J
$1
J
}
iss=$(gh issue list --state all --search "$terms" --limit 20 --json number,title,state,url 2>&1) || die "gh 이슈 검색 실패: $iss — 오프라인이면 --unavailable"
prs=$(gh pr list --state all --search "$issue" --limit 20 --json number,title,state,headRefName,url 2>&1) || die "gh PR 검색 실패: $prs"
fi_=$(fmt "$iss" "- 없음") || die "gh 출력 해석 실패: $iss"
fp_=$(fmt "$prs" "- 없음") || die "gh 출력 해석 실패: $prs"
br=$(git -C "$PWD" for-each-ref --format='%(refname:short)' refs/heads refs/remotes 2>/dev/null | grep -E "(^|[/#_-])$issue([/_-]|$)" | sed 's/^/- /')
{
  printf 'MSTDD PRECHECK %s\n' "$issue"
  printf -- '- 검색 시각: %s\n' "$(now_local)"
  printf -- '- 검색어: %s\n\n' "$terms"
  printf '### 비슷한 이슈(열림·닫힘)\n\n%s\n\n' "$fi_"
  printf '### 이 이슈 번호로 찾은 PR\n\n%s\n\n' "$fp_"
  printf '### 이 이슈 번호가 든 브랜치\n\n%s\n' "${br:-- 없음}"
} > "$tmp" && mv "$tmp" "$out"
echo "$out"
