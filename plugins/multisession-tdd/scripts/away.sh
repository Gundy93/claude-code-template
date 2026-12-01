#!/bin/sh
# 조정 세션의 부재 모드 표지. 저장소마다 하나(이 저장소의 패킷 폴더에 둔다). 시각은 이 스크립트가 찍는다.
#   away.sh on [메모]          부재 파일(away-<날짜시각>.md)과 표지 AWAY를 만들고 부재 파일 경로를 출력
#   away.sh add "<보류 항목>"  부재 파일의 보류 목록에 한 줄(시각 포함)
#   away.sh status             「away <경로> since <시각>」 또는 「present」
#   away.sh active             부재 중이면 종료 코드 0, 아니면 1
#   away.sh off                표지를 지우고 부재 파일에 종료 시각을 적은 뒤 그 경로를 출력
set -u
. "$(dirname "$0")/lib.sh"
gd=$(gates_dir "$PWD") || die "git 저장소 안에서 실행하라"
mk="$gd/AWAY"
cur() { [ -f "$mk" ] && f=$(cat "$mk") && [ -f "$f" ] && printf '%s' "$f"; }
cmd=${1:-}; [ $# -gt 0 ] && shift
case "$cmd" in
  on)
    f=$(cur) && die "이미 부재 중: $f"
    mkdir -p "$gd"; f="$gd/away-$(date '+%Y-%m-%d-%H%M').md"; n=1
    while [ -e "$f" ]; do n=$((n+1)); f="$gd/away-$(date '+%Y-%m-%d-%H%M')-$n.md"; done
    { printf '# 부재 모드\n\n- 시작: %s\n- 메모: %s\n\n## 보류 목록\n\n| 시각 | 항목 | 상태 |\n| --- | --- | --- |\n' "$(now_local)" "${1:-없음}"; } > "$f"
    printf '%s\n' "$f" > "$mk"; echo "$f" ;;
  add)
    f=$(cur) || die "부재 중이 아니다"
    item=${1:-}; [ -n "$item" ] || die "보류 항목 한 줄"
    item=$(printf '%s' "$item" | tr '\n|' '  ')
    printf '| %s | %s | 보류 |\n' "$(now_local)" "$item" >> "$f"; echo "$f" ;;
  status)
    if f=$(cur); then printf 'away %s since %s\n' "$f" "$(sed -n 's/^- 시작: //p' "$f" | head -n 1)"; else echo present; fi ;;
  active) cur >/dev/null ;;
  off)
    f=$(cur) || die "부재 중이 아니다"
    printf '\n- 종료: %s\n' "$(now_local)" >> "$f"; rm -f "$mk"; echo "$f" ;;
  *) sed -n '2,7p' "$0" | grep '^#'; exit 1 ;;
esac
