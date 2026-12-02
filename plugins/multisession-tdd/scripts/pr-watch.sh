#!/bin/sh
# 이슈 브랜치의 PR이 발행되면 검사 세션을 띄운다(발행을 기다려 사람 손을 덜어 주는 자동화).
#   pr-watch.sh <issue> [--minutes N] [--interval S] [--launcher <실행 파일>]
# 띄울 세션은 저장소 설정 prWatch.sessions([{name, prompt}], {issue}·{pr} 치환). 세션은 main 워크트리에서 연다.
# launcher는 「<실행 파일> <디렉토리> <세션 이름> <프롬프트>」로 부른다(셸을 거치지 않는다) — 사용자 설정
# session_launcher를 스킬이 넘긴다. 없으면 macOS는 Terminal 창에서 claude를 열고, 그 밖은 실행할 명령만 출력한다.
# 종료 코드: 0 띄움 / 1 시간 초과·설정 오류
set -u
. "$(dirname "$0")/lib.sh"
issue=${1:-}; [ -n "$issue" ] || { sed -n '2,7p' "$0" | grep '^#'; exit 1; }; shift
valid_id "$issue" || die "이슈 형식: $issue"
minutes=30; interval=15; launcher=""
while [ $# -gt 0 ]; do
  case "$1" in
    --minutes) [ $# -ge 2 ] || die "--minutes 뒤에 값"; minutes=$2; shift 2 ;;
    --interval) [ $# -ge 2 ] || die "--interval 뒤에 값"; interval=$2; shift 2 ;;
    --launcher) [ $# -ge 2 ] || die "--launcher 뒤에 값"; launcher=$2; shift 2 ;;
    *) die "모르는 인수 $1" ;;
  esac
done
case "$minutes$interval" in *[!0-9]*) die "--minutes·--interval은 0 이상의 정수" ;; esac
need_config "$PWD"
main=$(main_root_of "$PWD") || die "main 워크트리를 찾지 못했다"
command -v gh >/dev/null 2>&1 || die "gh가 없다"
# 저장소 설정은 믿지 않는다 — 이름은 식별자, 프롬프트는 셸 메타문자·줄바꿈 없이
n=$(cfg "$PWD" '.prWatch.sessions | if type == "array" then length else 0 end'); [ "${n:-0}" -gt 0 ] || die "설정 prWatch.sessions가 비었다"
i=0
while [ $i -lt "$n" ]; do
  # {pr}은 아직 모르므로 숫자 하나로 놓고 검사한다(실제 값도 숫자만 받는다)
  nm=$(cfg "$PWD" ".prWatch.sessions[$i].name" | sed -e "s/{issue}/$issue/g" -e "s/{pr}/1/g"); pp=$(cfg "$PWD" ".prWatch.sessions[$i].prompt" | sed -e "s/{issue}/$issue/g" -e "s/{pr}/1/g")
  valid_id "$nm" || die "prWatch.sessions[$i].name은 영숫자와 . _ - 만: $nm"
  [ -n "$pp" ] || die "prWatch.sessions[$i].prompt가 비었다"
  case "$pp" in *[\$\`\;\|\&\<\>\'\"\\]*) die "prWatch.sessions[$i].prompt에 셸 메타문자를 쓸 수 없다: $pp" ;; esac
  [ "$(printf '%s' "$pp" | wc -l | tr -d ' ')" = 0 ] || die "prWatch.sessions[$i].prompt는 한 줄"
  i=$((i+1))
done
# 찾을 브랜치 — 이 워크트리의 상태가 같은 이슈면 그 브랜치, 아니면 설정 패턴({slug} 자리는 무엇이든)
sj="$(state_dir "$PWD")/session.json"
if [ -f "$sj" ] && [ "$(json_get "$sj" issue)" = "$issue" ]; then pre=$(json_get "$sj" branch); suf=""; exact=1
else p=$(cfg "$PWD" '.branch'); [ -n "$p" ] || p='feature/{issue}-{slug}'; p=$(printf '%s' "$p" | sed "s/{issue}/$issue/g"); pre=${p%%\{slug\}*}; suf=${p#*\{slug\}}; exact=0; fi
find_pr() {
  gh pr list --state open --limit 100 --json number,headRefName 2>/dev/null | jq -r --arg pre "$pre" --arg suf "$suf" --argjson exact "$exact" \
    '[.[] | select(if $exact == 1 then .headRefName == $pre else (.headRefName | startswith($pre) and endswith($suf)) end) | .number] | first // empty' 2>/dev/null
}
deadline=$(( $(date +%s) + minutes * 60 ))
pr=$(find_pr)
while [ -z "$pr" ]; do
  [ "$(date +%s)" -lt "$deadline" ] || { echo "${minutes}분 동안 이슈 $issue 브랜치(${pre}…$suf)의 열린 PR이 나오지 않았다" >&2; exit 1; }
  sleep "$interval"; pr=$(find_pr)
done
case "$pr" in *[!0-9]*) die "PR 번호 해석 실패: $pr" ;; esac
echo "PR #$pr 발견 — 세션 ${n}개를 띄운다($main)"
i=0
while [ $i -lt "$n" ]; do
  nm=$(cfg "$PWD" ".prWatch.sessions[$i].name" | sed -e "s/{issue}/$issue/g" -e "s/{pr}/$pr/g")
  pp=$(cfg "$PWD" ".prWatch.sessions[$i].prompt" | sed -e "s/{issue}/$issue/g" -e "s/{pr}/$pr/g")
  if [ -n "$launcher" ]; then "$launcher" "$main" "$nm" "$pp" || die "launcher 실패: $nm"
  elif [ "$(uname -s)" = Darwin ] && command -v osascript >/dev/null 2>&1 && plain_path "$main"; then
    osascript -e "tell application \"Terminal\" to do script \"cd '$main' && claude -n $nm '$pp'\"" -e 'tell application "Terminal" to activate' >/dev/null || die "Terminal 실행 실패: $nm"
  else printf 'cd %s && claude -n %s %s\n' "$main" "$nm" "'$pp'"; fi
  echo "띄움: $nm ($pp)"
  i=$((i+1))
done
