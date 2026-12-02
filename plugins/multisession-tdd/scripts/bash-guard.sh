#!/bin/sh
# PreToolUse(Bash) 훅. 명령 문자열을 읽어 우회 수단을 막는다(exit 2 + stderr). 최선 노력이다 —
# python·스크립트 파일·변수로 감춘 쓰기는 여기서 못 잡고, phase.sh 전이의 결과 검사(testdiff·승인된 GATE1 대조)가 잡는다.
#   항상: 상태 파일 직접 쓰기, 마스터 세션의 판정 파일 쓰기·판정 뼈대 만들기, precheck.md·force-used 직접 쓰기,
#     마스터 세션의 저장소 설정 쓰기, 판정 없는 phase.sh --force(설정이 있는 저장소 — 이름이 같은 다른 스크립트는 건드리지 않는다)
#   설정(.claude/multisession-tdd.json)이 있는 저장소: --no-verify · commit -n · core.hooksPath, push --force·-f·+refspec
#     (--force-with-lease는 허용), 기본 브랜치(설정 base)로의 push, --all·--mirror push
#   동결 단계: 동결 대상에 대한 sed -i · perl -i · 리다이렉트 · tee · cp·mv·ln·install 대상 · mv 원본 · rm · git checkout · git restore · git rm·mv
#   경고만(설정이 있는 저장소): 따옴표 없는 heredoc(<<EOF) 본문의 백틱(명령 치환으로 실행된다)
# PR 생성·머지는 막지 않는다(사용자가 지시하는 일). cd·pushd는 따라가고, 판정할 수 없는 cd 뒤의 상대 경로 쓰기는 막는다.
set -u
. "$(dirname "$0")/lib.sh"
deny() { printf '[multisession-tdd] %s\n' "$*" >&2; exit 2; }
input=$(cat 2>/dev/null) || exit 0
frozen_at() { _sd=$(state_dir "$1"); [ -f "$_sd/phase" ] && frozen_phase "$(cat "$_sd/phase")"; }
if ! command -v jq >/dev/null 2>&1; then
  frozen_at "$PWD" && deny "jq가 없어 명령을 판정할 수 없다. jq를 설치하라."
  exit 0
fi
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null) || { frozen_at "$PWD" && deny "훅 입력을 읽지 못했다"; exit 0; }
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
sid=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
[ -n "$cmd" ] || exit 0
[ -n "$cwd" ] || cwd=$PWD

# 1) heredoc 본문을 떼어 낸다(본문은 명령이 아니다). 따옴표·주석·산술식 안의 <<는 heredoc이 아니다.
#    따옴표 없는 heredoc 본문의 백틱은 경고(종료 코드 3). 끝 태그가 없으면 삼킨 줄을 명령으로 되돌린다.
code=$(printf '%s\n' "$cmd" | awk '
  function scan(line,   i, n, c, q, d, h, t, quoted, strip) {
    q = ""; d = 0; n = length(line)
    for (i = 1; i <= n; i++) {
      c = substr(line, i, 1)
      if (q == "'"'"'") { if (c == "'"'"'") q = ""; continue }
      if (q == "\"") { if (c == "\\") { i++; continue } if (c == "\"") q = ""; continue }
      if (c == "\\") { i++; continue }
      if (c == "'"'"'" || c == "\"") { q = c; continue }
      if (c == "#" && (i == 1 || substr(line, i - 1, 1) ~ /[ \t;&|(]/)) return
      if (substr(line, i, 3) == "$((") { d++; i += 2; continue }
      if (d > 0 && substr(line, i, 2) == "))") { d--; i++; continue }
      if (d == 0 && substr(line, i, 2) == "<<" && substr(line, i + 2, 1) != "<") {
        h = substr(line, i + 2); strip = (h ~ /^-/); sub(/^-?[ \t]*/, "", h)
        quoted = (h ~ /^[\\"'"'"']/)
        if (match(h, /^[\\"'"'"']?[A-Za-z_][A-Za-z0-9_]*/)) {
          t = substr(h, RSTART, RLENGTH); gsub(/[\\"'"'"']/, "", t)
          nq++; qtag[nq] = t; qquo[nq] = quoted; qstr[nq] = strip
        }
        i++
      }
    }
  }
  inh {
    l = $0; if (strip) sub(/^\t+/, "", l)
    if (l == tag) { inh = 0; buf = ""; if (hq < nq) { hq++; tag = qtag[hq]; quoted = qquo[hq]; strip = qstr[hq]; inh = 1 } ; next }
    if (!quoted && index($0, "`") > 0) warn = 1
    buf = buf $0 "\n"; next
  }
  { print; nq = 0; hq = 0; scan($0)
    if (nq > 0) { hq = 1; tag = qtag[1]; quoted = qquo[1]; strip = qstr[1]; inh = 1; buf = "" } }
  END { if (inh) printf "%s", buf; exit (warn ? 3 : 0) }')
hrc=$?
case $hrc in 0|3) ;; *) deny "명령을 판정할 수 없다(heredoc 해석 실패)" ;; esac
warn=0; [ $hrc -eq 3 ] && warn=1

# 2) 토큰화 — 한 줄이 명령 하나, 토큰은 \037로 구분. 따옴표는 벗기고, 리다이렉트는 ">"·">>" 토큰 + 대상.
US=$(printf '\037')
segs=$(printf '%s\n' "$code" | awk -v US="$US" '
  function emit() { if (have) line = line (line == "" ? "" : US) tok; tok = ""; have = 0 }
  function endseg() { emit(); if (line != "") print line; line = "" }
  { s = $0 "\n"; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (inq == "'"'"'") { if (c == "'"'"'") inq = ""; else tok = tok c; continue }
      if (inq == "\"") { if (c == "\\" && i < n) { i++; tok = tok substr(s, i, 1); continue } if (c == "\"") inq = ""; else tok = tok c; continue }
      if (c == "'"'"'" || c == "\"") { inq = c; have = 1; continue }
      if (c == "\\" && i < n) { i++; d = substr(s, i, 1); if (d != "\n") { tok = tok d; have = 1 } continue }
      if (c == "#" && !have) { while (i < n && substr(s, i + 1, 1) != "\n") i++; continue }
      if (c == " " || c == "\t") { emit(); continue }
      if (c == "\n" || c == ";") { endseg(); continue }
      if (c == "|") { if (substr(s, i + 1, 1) == "|") i++; endseg(); continue }
      if (c == "&") { nx = substr(s, i + 1, 1)
        if (nx == "&") { i++; endseg(); continue }
        if (nx == ">") { emit(); i++; op = ">"; if (substr(s, i + 1, 1) == ">") { i++; op = ">>" } tok = op; have = 1; emit(); continue }
        endseg(); continue }
      if (c == ">") { if (tok ~ /^[0-9]+$/) { tok = ""; have = 0 } else emit()
        op = ">"; if (substr(s, i + 1, 1) == ">") { i++; op = ">>" } else if (substr(s, i + 1, 1) == "|") i++
        tok = op; have = 1; emit(); continue }
      if (c == "<") { emit(); while (substr(s, i + 1, 1) == "<") i++; tok = "<"; have = 1; emit(); continue }
      if (c == "(" || c == ")" || c == "`" || c == "{" || c == "}") { endseg(); continue }
      if (c == "$" && substr(s, i + 1, 1) == "(") { i++; endseg(); continue }
      tok = tok c; have = 1
    } }
  END { endseg() }') || deny "명령을 판정할 수 없다(토큰화 실패)"

top=$(top_of "$cwd")
sd=$(state_dir "$top")
frozen_now=0; frozen_at "$top" && frozen_now=1
master=0; is_master "$cwd" "$sid" && master=1
bd=$cwd   # cd·pushd를 따라가는 기준 디렉토리. 빈 값 = 판정할 수 없는 cd 뒤
absp() {   # absp <경로> [기준] — 기준이 비면(판정 불가) 상대 경로는 실패
  case "$1" in
    /*) printf '%s' "$1" ;;
    "~") printf '%s' "$HOME" ;;
    "~/"*) printf '%s/%s' "$HOME" "${1#\~/}" ;;
    *) _base=${2-$bd}; [ -n "$_base" ] || return 1; printf '%s/%s' "$_base" "$1" ;;
  esac
}
pathspec_args() {   # 동결 대상 pathspec(:(top,glob)…) — 한 줄에 하나
  _magic="top,glob"; [ "$(git -C "$top" config --get core.ignorecase 2>/dev/null)" = true ] && _magic="top,glob,icase"
  frozen_specs "$top" | while IFS= read -r _g; do [ -n "$_g" ] && printf ':(%s)%s\n' "$_magic" "$_g"; done
}
# 동결 대상을 건드리나 — 파일이면 그 경로(링크 포함), 디렉토리면 그 안의 동결 파일이 하나라도 있는지(git 한 번)
touches_frozen() {
  if [ -d "$1" ] && [ ! -L "$1" ]; then
    _pre=$(git -C "$1" rev-parse --show-prefix 2>/dev/null) || return 1
    _specs=$(pathspec_args); [ -n "$_specs" ] || return 0
    set -f; _old_ifs=$IFS; IFS='
'
    # shellcheck disable=SC2086
    _hit=$(git -C "$top" ls-files -co --exclude-standard --full-name -- $_specs 2>/dev/null | awk -v p="$_pre" 'p == "" || index($0, p) == 1 { print; exit }')
    IFS=$_old_ifs; set +f
    [ -n "$_hit" ]; return
  fi
  is_frozen_path "$1" "$top"; [ $? -ne 1 ]
}
# 쓰기 대상 하나를 검사한다 — chk_write <경로> <무엇으로> [기준 디렉토리]
chk_write() {
  [ -n "$1" ] || return 0
  case "$1" in /dev/null|/dev/stdout|/dev/stderr|/dev/tty|"&"*) return 0 ;; esac
  a=$(absp "$1" "${3-$bd}") || deny "판정할 수 없는 cd 뒤의 상대 경로 쓰기($2): $1 — 절대 경로로 쓰거나 cd 대상을 글자 그대로 적는다"
  if why=$(write_violation "$a" "$cwd" "$sid"); then deny "$why ($2)"; fi
  if [ $frozen_now -eq 1 ] && touches_frozen "$a"; then
    deny "단계 $(cat "$sd/phase") 에서는 동결 대상을 바꿀 수 없다($2): $1 — 테스트가 틀렸다면 RED-REOPEN 요청으로 마스터에 보고하라."
  fi
}
# 디렉토리로 복사·이동하면 그 안의 같은 이름이 대상이다
chk_into() {   # chk_into <대상> <무엇으로> <원본…>
  _dst=$1; _what=$2; shift 2
  _ad=$(absp "$_dst") || deny "판정할 수 없는 cd 뒤의 상대 경로 쓰기($_what): $_dst"
  case "$_dst" in */) _isdir=1 ;; *) if [ -d "$_ad" ]; then _isdir=1; else _isdir=0; fi ;; esac
  if [ $_isdir -eq 1 ]; then for _s in "$@"; do chk_write "${_ad%/}/$(basename "$_s")" "$_what"; done
  else chk_write "$_dst" "$_what"; fi
}

# 저장소 git 규칙에 쓰는 값
cfg_ok=0; has_config "$cwd" && cfg_ok=1
basebr=""; [ $cfg_ok -eq 1 ] && { b=$(cfg_base "$cwd"); basebr=${b#*/}; }

check_git() {   # check_git <git -C 디렉토리> <하위 명령> <인수…>
  gdir=$1; sub=$2; shift 2
  for t in "$@"; do [ "$t" = "--no-verify" ] && [ $cfg_ok -eq 1 ] && deny "--no-verify 금지 — 훅을 건너뛰지 않는다(git $sub)"; done
  case "$sub" in
    config)
      [ $cfg_ok -eq 1 ] || return 0
      ro=0; hp=0; for t in "$@"; do case "$t" in --get|--get-all|--list|-l|--get-regexp) ro=1 ;; core.hooksPath|core.hookspath) hp=1 ;; esac; done
      [ $hp -eq 1 ] && [ $ro -eq 0 ] && deny "core.hooksPath를 바꾸지 않는다 — 커밋 훅을 끄는 것과 같다" ;;
    commit)
      [ $cfg_ok -eq 1 ] || return 0
      skip=0
      for t in "$@"; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$t" in
          --) break ;;
          -m|-F|-C|-c|-t|--author|--date|--file|--message|--template|--reuse-message|--reedit-message|--fixup|--squash|--trailer|--cleanup) skip=1 ;;
          --*) ;;
          -?*) cl=${t#-}
               while [ -n "$cl" ]; do ch=$(printf '%.1s' "$cl"); cl=${cl#?}
                 case "$ch" in n) deny "commit -n(--no-verify) 금지 — 훅을 건너뛰지 않는다" ;; m|F|C|c|t) [ -z "$cl" ] && skip=1; break ;; S|u) break ;; esac
               done ;;
        esac
      done ;;
    push)
      [ $cfg_ok -eq 1 ] || return 0
      skip=0; remote=""; nref=0
      for t in "$@"; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$t" in
          --force-with-lease|--force-with-lease=*|--force-if-includes) ;;
          --force|--force=*) deny "git push --force 금지 — --force-with-lease를 쓴다" ;;
          --all|--mirror) deny "git push $t 금지 — 기본 브랜치까지 밀어 넣는다" ;;
          -o|--push-option|--repo|--receive-pack|--exec) skip=1 ;;
          --*) ;;
          -?*) cl=${t#-}
               while [ -n "$cl" ]; do ch=$(printf '%.1s' "$cl"); cl=${cl#?}
                 case "$ch" in f) deny "git push -f 금지 — --force-with-lease를 쓴다" ;; o) [ -z "$cl" ] && skip=1; break ;; esac
               done ;;
          *) if [ -z "$remote" ]; then remote=$t; continue; fi
             nref=$((nref+1))
             case "$t" in +*) deny "git push +refspec(강제) 금지: $t" ;; esac
             case "$t" in *:*) dst=${t#*:} ;; HEAD) dst=$(git -C "$gdir" symbolic-ref --short -q HEAD 2>/dev/null) ;; *) dst=$t ;; esac
             dst=${dst#refs/}; dst=${dst#heads/}
             [ -n "$basebr" ] && [ "$dst" = "$basebr" ] && deny "기본 브랜치($basebr)로 직접 push 금지: $t" ;;
        esac
      done
      if [ $nref -eq 0 ] && [ -n "$basebr" ]; then
        curb=$(git -C "$gdir" symbolic-ref --short -q HEAD 2>/dev/null)
        [ "$curb" = "$basebr" ] && deny "기본 브랜치($basebr)에서 refspec 없는 push 금지 — 브랜치를 명시한다"
      fi ;;
    checkout)
      seen=0; pos=0
      for t in "$@"; do
        if [ $seen -eq 1 ]; then chk_write "$t" "git checkout --" "$gdir"; continue; fi
        case "$t" in --) seen=1 ;; -*) ;; *) pos=$((pos+1)); _p=$(absp "$t" "$gdir") || continue; [ $pos -gt 1 ] || [ -e "$_p" ] && [ -e "$_p" ] && chk_write "$t" "git checkout" "$gdir" ;; esac
      done ;;
    restore)
      staged=0; wt=0; for t in "$@"; do case "$t" in --staged|-S) staged=1 ;; --worktree|-W) wt=1 ;; esac; done
      [ $staged -eq 1 ] && [ $wt -eq 0 ] && return 0
      skip=0
      for t in "$@"; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$t" in -s|--source) skip=1 ;; --) ;; -*) ;; *) chk_write "$t" "git restore" "$gdir" ;; esac
      done ;;
    rm|mv) for t in "$@"; do case "$t" in -*) ;; *) chk_write "$t" "git $sub" "$gdir" ;; esac; done ;;
  esac
}

tmpf=$(mktemp "${TMPDIR:-/tmp}/mstdd-bg.XXXXXX") || deny "임시 파일을 만들 수 없다"
trap 'rm -f "$tmpf"' EXIT
printf '%s\n' "$segs" > "$tmpf"
IFS_OLD=$IFS
while IFS= read -r seg; do
  [ -n "$seg" ] || continue
  set -f; IFS=$US; set -- $seg; IFS=$IFS_OLD; set +f
  # 리다이렉트 대상은 명령과 무관하게 검사하고 인수에서 뺀다
  rest=""
  while [ $# -gt 0 ]; do
    t=$1; shift
    case "$t" in
      ">"|">>") chk_write "${1:-}" "리다이렉트"; [ $# -gt 0 ] && shift ;;
      "<") [ $# -gt 0 ] && shift ;;
      *) rest="$rest$US$t" ;;
    esac
  done
  set -f; IFS=$US; set -- ${rest#"$US"}; IFS=$IFS_OLD; set +f
  # 앞의 환경 변수 대입·제어 키워드·래퍼는 건너뛴다
  while [ $# -gt 0 ]; do
    case "$1" in
      *=*|if|then|elif|else|fi|do|done|while|until|!|sudo|command|builtin|env|time|nohup|exec|xargs|nice) shift ;;
      timeout) shift; [ $# -gt 0 ] && shift ;;
      *) break ;;
    esac
  done
  [ $# -gt 0 ] || continue
  c=${1##*/}; shift
  case "$c" in
    cd|pushd)
      if [ $# -eq 0 ]; then bd=$HOME
      else case "$1" in -|*'$'*|*'`'*|*'*'*|*'?'*) bd="" ;; *) bd=$(absp "$1") || bd="" ;; esac; fi
      continue ;;
    popd) bd=""; continue ;;
    sh|bash|dash|zsh|ksh)
      # sh -c '<명령>'은 그 문자열을 다시 판정한다
      if [ "${1:-}" = "-c" ] && [ $# -ge 2 ]; then
        _sub=$(jq -n --arg c "${bd:-$cwd}" --arg cmd "$2" --arg s "$sid" '{cwd:$c, session_id:$s, tool_input:{command:$cmd}}' | sh "$0" 2>&1 >/dev/null) || deny "${_sub#\[multisession-tdd\] } ($c -c)"
      fi ;;
    git)
      gdir=$bd
      while [ $# -gt 0 ]; do
        case "$1" in
          -C) [ $# -ge 2 ] || break; gdir=$(absp "$2" "$gdir") || gdir=""; shift 2 ;;
          -c) [ $# -ge 2 ] || break
              case "$2" in core.hooksPath=*|core.hookspath=*) [ $cfg_ok -eq 1 ] && deny "git -c core.hooksPath 금지 — 커밋 훅을 끄는 것과 같다" ;; esac
              shift 2 ;;
          --git-dir=*|--work-tree=*|--no-pager|--bare|-P|--paginate|--no-optional-locks) shift ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      [ $# -gt 0 ] || continue
      sub=$1; shift
      check_git "$gdir" "$sub" "$@" ;;
    sed|gsed)
      inpl=0; for t in "$@"; do case "$t" in --in-place*|-i*) inpl=1 ;; --*) ;; -*i*) inpl=1 ;; esac; done
      [ $inpl -eq 1 ] && for t in "$@"; do case "$t" in -*) ;; *) chk_write "$t" "sed -i" ;; esac; done ;;
    perl)
      inpl=0; skip=0
      for t in "$@"; do case "$t" in --*|-M*|-m*|-I*|-e|-E) ;; -*i*) inpl=1 ;; esac; done
      [ $inpl -eq 1 ] && for t in "$@"; do
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$t" in -e|-E) skip=1 ;; -*) ;; *) chk_write "$t" "perl -i" ;; esac
      done ;;
    tee) for t in "$@"; do case "$t" in -*) ;; *) chk_write "$t" "tee" ;; esac; done ;;
    cp|install|ln)
      last=""; srcs=""; for t in "$@"; do case "$t" in -*) ;; *) [ -n "$last" ] && srcs="$srcs$US$last"; last=$t ;; esac; done
      [ -n "$last" ] || continue
      set -f; IFS=$US; set -- ${srcs#"$US"}; IFS=$IFS_OLD; set +f
      chk_into "$last" "$c 대상" "$@" ;;
    mv)
      last=""; srcs=""; for t in "$@"; do case "$t" in -*) ;; *) [ -n "$last" ] && srcs="$srcs$US$last"; last=$t ;; esac; done
      [ -n "$last" ] || continue
      set -f; IFS=$US; set -- ${srcs#"$US"}; IFS=$IFS_OLD; set +f
      for s in "$@"; do chk_write "$s" "mv 원본"; done
      chk_into "$last" "mv 대상" "$@" ;;
    rm|truncate|touch|unlink|shred) for t in "$@"; do case "$t" in -*) ;; *) chk_write "$t" "$c" ;; esac; done ;;
  esac
  # phase.sh --force는 판정 번호와 함께만(검사 자체는 phase.sh가 한다). 마스터 세션은 판정 뼈대를 만들지 않는다.
  isphase=0; isgate=0; hasforce=0; hasverdict=0; vt=0
  case "$c" in phase.sh) isphase=1 ;; gate.sh) isgate=1 ;; esac
  for t in "$@"; do case "$t" in *phase.sh) isphase=1 ;; *gate.sh) isgate=1 ;; --force) hasforce=1 ;; --verdict) hasverdict=1 ;; verdict-template) vt=1 ;; esac; done
  if [ $cfg_ok -eq 1 ] && [ $isphase -eq 1 ] && [ $hasforce -eq 1 ] && [ $hasverdict -eq 0 ]; then
    deny "phase.sh --force는 검토 세션 판정 번호와 함께만: --force --verdict <NN> (판정에 「FORCE: <현재>→<다음>」 줄)"
  fi
  if [ $isgate -eq 1 ] && [ $vt -eq 1 ] && [ $master -eq 1 ]; then
    deny "마스터 세션은 판정 뼈대(gate.sh verdict-template)를 만들지 않는다 — 판정은 검토 세션이 쓴다"
  fi
done < "$tmpf"

# 경고는 이 플러그인을 쓰는 저장소(설정 있음)에서만 — 다른 프로젝트 세션에는 끼어들지 않는다
if [ $warn -eq 1 ] && [ $cfg_ok -eq 1 ]; then
  jq -n '{hookSpecificOutput:{hookEventName:"PreToolUse", additionalContext:"multisession-tdd 경고: 따옴표 없는 heredoc(<<EOF) 본문에 백틱이 있다 — 셸이 명령 치환으로 실행한다. 글자 그대로 쓰려면 <<'"'"'EOF'"'"'처럼 구분자를 따옴표로 감싼다."}}'
fi
exit 0
