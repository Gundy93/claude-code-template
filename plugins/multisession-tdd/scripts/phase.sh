#!/bin/sh
# 상태 변경의 유일한 경로. cwd(=$PWD) 기준 상태 디렉토리를 쓴다.
#   phase.sh init <issue> --branch B --plan P --review R --master M [--worktree W] [--base <원격>/<브랜치>]
#     --base 생략 시 wt.sh가 남긴 state/<key>/base, 그것도 없으면 설정 base
#   phase.sh set <PHASE> [--note "..."] [--force --verdict <NN>]
#     게이트(GATE1·2·3·RED_REOPEN)에서 나갈 때는 이번 seq의 채운 패킷과 값이 맞는 판정이 있어야 한다.
#     동결 단계에서 나갈 때는 testdiff로 동결 대상이 그대로인지 본다(방법과 무관하게 결과로 잡는다).
#     허용 표 밖 전이는 --force --verdict <NN> — 그 판정에 「FORCE: <현재>→<다음>」 줄이 있어야 하고 한 번만 쓴다.
#   phase.sh wait <review|resource|user|stop|ci> ["설명"]   대기 선언 — Stop 훅이 한 번 통과시키고 지운다
#   phase.sh base <원격>/<브랜치>      스택 PR의 선행이 머지된 뒤 base 전환
#   phase.sh redsha <sha> --note "..." [--force --verdict <NN>]  base를 merge한 뒤 새 RED 기준(동결 기준점)
#     <sha>는 이전 redSha를 조상으로 둔 머지 커밋이어야 한다. 그 밖은 판정의 「FORCE: redsha」 줄로만
#   phase.sh freeze set <목록 파일> | show | clear   이슈별 동결 목록(INIT·RED에서만 바꾼다)
#   phase.sh swept "<요약>"   DONE·HALT 뒤 이 이슈의 진행 메모리를 정리했다는 선언(Stop 훅이 그 전까지 막는다)
#   phase.sh get | show | status | clear
set -u
. "$(dirname "$0")/lib.sh"
sd=$(state_dir "$PWD"); sj="$sd/session.json"
usage() { sed -n '2,15p' "$0" | grep '^#'; exit 1; }
need() { [ -f "$sj" ] && [ -f "$sd/phase" ] || die "활성 상태 없음: $sd (phase.sh init 먼저)"; }
log() { printf '%s  %s\n' "$(now_iso)" "$(printf '%s' "$1" | tr '\r\n' '  ')" >> "$sd/log"; }   # 한 항목 한 줄 — 값의 줄바꿈이 가짜 로그 줄을 만들지 못하게
head_sha() { git -C "$PWD" rev-parse HEAD 2>/dev/null || echo ""; }
val() { [ $# -ge 2 ] || die "$1 뒤에 값이 필요하다"; }
PHASES="INIT RED GATE1 GREEN GATE2 REFACTOR REVIEW GATE3 PR DONE RED_REOPEN HALT"
WAITS="review resource user stop ci"
known() { for p in $PHASES; do [ "$p" = "$1" ] && return 0; done; return 1; }

allowed() {
  case "$1:$2" in
    INIT:RED|RED:GATE1|GATE1:GREEN|GATE1:RED|GREEN:GATE2|GATE2:REFACTOR|GATE2:GREEN|REFACTOR:REVIEW|REVIEW:GATE3|GATE3:PR|GATE3:REVIEW|PR:DONE) return 0 ;;
    # 테스트가 틀렸다는 요청 — 동결 단계 어디서든 RED_REOPEN으로. 나갈 때 재개정 판정이 필요하다
    GREEN:RED_REOPEN|REFACTOR:RED_REOPEN|REVIEW:RED_REOPEN|GATE2:RED_REOPEN|GATE3:RED_REOPEN|PR:RED_REOPEN|DONE:RED_REOPEN) return 0 ;;
    RED_REOPEN:RED|RED_REOPEN:GREEN|RED_REOPEN:REFACTOR|RED_REOPEN:REVIEW) return 0 ;;
    PR:REVIEW|DONE:REVIEW) return 0 ;;   # 발행 뒤 리뷰 반영 — 수정은 REVIEW(동결)에서 하고 GATE-3을 다시 받는다
    *:HALT) return 0 ;;
  esac
  return 1
}
# 게이트에서 나갈 때 필요한 판정 값
want_verdict() {
  case "$1:$2" in
    GATE1:GREEN|GATE2:REFACTOR|GATE3:PR) echo APPROVED ;;
    GATE1:RED|GATE2:GREEN|GATE3:REVIEW|GATE2:RED_REOPEN|GATE3:RED_REOPEN) echo CHANGES_REQUESTED ;;
    RED_REOPEN:RED) echo RED_REOPEN_APPROVED ;;
    RED_REOPEN:GREEN|RED_REOPEN:REFACTOR|RED_REOPEN:REVIEW) echo REJECTED ;;
    *) echo "" ;;
  esac
}
issue_gd() { printf '%s/%s' "$(gates_dir "$PWD")" "$(json_get "$sj" issue)"; }
# 이번 seq 패킷 + 판정 검사 — gate_exit <현재> <다음>
gate_exit() {
  w=$(want_verdict "$1" "$2"); [ -n "$w" ] || die "판정으로 나갈 수 없는 전이: $1 → $2"
  seq=$(json_get "$sj" gateSeq); case "$seq" in ''|*[!0-9]*) seq=0 ;; esac
  nn=$(printf '%02d' "$seq"); gd=$(issue_gd)
  pk="$gd/$nn-$1.md"
  [ -f "$pk" ] || die "이번 seq($nn)의 $1 패킷이 없다: $pk (gate.sh prepare $1)"
  sh "$(dirname "$0")/gate.sh" check "$pk" >/dev/null 2>&1 || die "패킷에 자리표시가 남았다 — gate.sh check $pk"
  got=$(sh "$(dirname "$0")/gate.sh" verdict-check "$gd/$nn-verdict.md" 2>&1) || die "판정 검사 실패(seq $nn): $got"
  case "$(head -n 1 "$gd/$nn-verdict.md")" in "MSTDD VERDICT $(json_get "$sj" issue) seq=$nn gate=$1 packet="*) ;;
    *) die "판정(seq $nn)이 이 이슈의 $1 판정이 아니다: $(head -n 1 "$gd/$nn-verdict.md")" ;; esac
  [ "$got" = "$w" ] || die "판정 값이 맞지 않는다: $1 → $2 에는 $w, 판정(seq $nn)은 $got"
  vnote="verdict=$nn"
}
# 재개정 기각 뒤 돌아갈 작업 단계 — 출발 단계 기준(게이트를 건너뛰지 못하게)
reopen_return() {
  case "$1" in GREEN|GATE2) echo GREEN ;; REFACTOR) echo REFACTOR ;; REVIEW|GATE3|PR|DONE) echo REVIEW ;; *) echo "" ;; esac
}
# --force 근거 — force_ok <NN> <FORCE 줄 값>
force_ok() {
  case "$1" in ''|*[!0-9]*) die "--verdict 값은 판정 번호(NN)" ;; esac
  nn=$(printf '%02d' "$(printf '%s' "$1" | sed 's/^0*//; s/^$/0/')"); gd=$(issue_gd); v="$gd/$nn-verdict.md"
  got=$(sh "$(dirname "$0")/gate.sh" verdict-check "$v" 2>&1) || die "판정 검사 실패($v): $got"
  case "$got" in APPROVED|RED_REOPEN_APPROVED) ;; *) die "--force 근거 판정은 APPROVED·RED_REOPEN_APPROVED여야 한다(지금 $got)" ;; esac
  case "$(head -n 1 "$v")" in "MSTDD VERDICT $(json_get "$sj" issue) seq=$nn "*) ;; *) die "판정 $nn 은 이 이슈의 판정이 아니다" ;; esac
  grep -qxF "FORCE: $2" "$v" || die "판정 $nn 에 「FORCE: $2」 줄이 없다 — 검토 세션이 그 전이를 허가해야 한다"
  # 사용 기록은 이슈 단위(게이트 폴더) — 워크트리를 새로 만들어도 다시 쓰지 못하게
  if grep -qxF "$nn $2" "$gd/force-used" 2>/dev/null || grep -qF "FORCED verdict=$nn force=$2" "$sd/log" 2>/dev/null; then die "판정 $nn 의 「FORCE: $2」는 이미 썼다(한 번만)"; fi
  fnote="FORCED verdict=$nn force=$2"; fuse="$gd/force-used"; fline="$nn $2"
}
# 결과 검사 — 동결 단계(+GATE1·DONE)에서 나갈 때 동결 대상이 그대로인가
needs_testdiff() {
  case "$2" in RED|HALT) return 1 ;; esac
  case "$1" in GATE1|DONE) return 0 ;; esac
  frozen_phase "$1"
}
# 승인된 GATE1 패킷이 기준이다 — 상태 파일(redSha·동결 스냅숏)은 앞 겹(훅)만 지키므로 판정이 묶은 패킷과 대조한다
anchor_check() {
  gd=$(issue_gd); issue=$(json_get "$sj" issue); P=""; pk=""
  for f in $(ls -1 "$gd" 2>/dev/null | grep -E '^[0-9]+-GATE1\.md$' | sort -rn); do
    n=${f%%-*}; v="$gd/$n-verdict.md"
    [ "$(sh "$(dirname "$0")/gate.sh" verdict-check "$v" 2>/dev/null)" = APPROVED ] || continue
    case "$(head -n 1 "$v")" in "MSTDD VERDICT $issue seq=$n gate=GATE1 packet="*) pk="$gd/$f"; break ;; esac
  done
  [ -n "$pk" ] || die "동결 검사 불가 — 승인된 GATE1 패킷이 없다(fail-closed)"
  P=$(sed -n 's/.* RED sha: \([0-9a-f]\{7,\}\) · .*/\1/p' "$pk" | head -n 1)
  [ -n "$P" ] || die "동결 검사 불가 — 승인된 GATE1 패킷($pk)에서 RED sha를 읽지 못했다"
  # 동결 범위: 상태의 스냅숏 == 승인된 패킷의 「동결 범위」
  want=$(sed -n '/^## 동결 범위/,/^## /p' "$pk" | sed -n 's/^- //p' | sort)
  have=$(frozen_specs "$PWD" | sort)
  [ -n "$want" ] && [ "$want" = "$have" ] || die "동결 범위가 승인된 GATE1 패킷($pk)과 다르다 — 상태 파일이 바뀌었다(fail-closed)"
  # redSha: 승인된 RED sha와 같거나, 그 뒤 base를 합친 것만(동결 경로가 base 쪽 내용과 같다)
  red=$(json_get "$sj" redSha)
  [ "$red" = "$P" ] && return 0
  git -C "$PWD" merge-base --is-ancestor "$P" "$red" 2>/dev/null || die "redSha $red 가 승인된 GATE1의 RED sha $P 의 후손이 아니다(fail-closed)"
  base_side_only "$P" "$red" || die "redSha가 승인된 GATE1 이후 base 밖에서 테스트를 바꾼 커밋을 가리킨다 — GATE1 기준 $P"
}
# diff_frozen <a> <b> — 두 커밋 사이에 바뀐 동결 경로(한 줄에 하나)
diff_frozen() {
  _a=$1; _z=$2; set -f; set --
  while IFS= read -r _g; do [ -n "$_g" ] && set -- "$@" ":(glob)$_g"; done <<SPECS
$(frozen_specs "$PWD")
SPECS
  set +f; [ $# -gt 0 ] || return 2
  git -C "$PWD" diff --name-only "$_a" "$_z" -- "$@"
}
# base_side_only <옛 기준> <새 기준> — 사이에 바뀐 동결 경로가 모두 base 쪽 내용과 같은가
base_side_only() {
  _o=$1; _n=$2; _b=$(json_get "$sj" base)
  _mb=$(git -C "$PWD" merge-base "$_n" "$_b" 2>/dev/null) || return 1
  _ch=$(diff_frozen "$_o" "$_n") || return 1
  while IFS= read -r _f; do
    [ -n "$_f" ] || continue
    [ "$(git -C "$PWD" rev-parse -q --verify "$_n:$_f" 2>/dev/null)" = "$(git -C "$PWD" rev-parse -q --verify "$_mb:$_f" 2>/dev/null)" ] || return 1
  done <<CH
$_ch
CH
  return 0
}
check_frozen() {
  anchor_check
  out=$(sh "$(dirname "$0")/testdiff.sh" -C "$PWD" 2>&1); rc=$?
  case $rc in
    0) ;;
    1) die "동결 위반 — 동결 대상이 RED 기준점 이후 바뀌었다(편집 수단과 무관). 되돌리거나 RED_REOPEN을 요청하라:
$out" ;;
    *) die "동결 검사 불가(fail-closed) — 고친 뒤 다시: $out" ;;
  esac
}

cmd=${1:-}; [ -n "$cmd" ] || usage; shift
case "$cmd" in
  init)
    issue=${1:-}; [ -n "$issue" ] || usage; shift
    valid_id "$issue" || die "이슈는 영숫자와 . _ - 만(-로 시작 불가): $issue"
    need_config "$PWD"
    branch=""; plan=""; review=""; master=""; wt=$(top_of "$PWD"); base=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --branch) val "$@"; branch=$2; shift 2 ;; --plan) val "$@"; plan=$2; shift 2 ;; --review) val "$@"; review=$2; shift 2 ;;
        --master) val "$@"; master=$2; shift 2 ;; --worktree) val "$@"; wt=$2; shift 2 ;; --base) val "$@"; base=$2; shift 2 ;;
        *) die "모르는 인수 $1" ;;
      esac
    done
    [ -n "$branch" ] && [ -n "$plan" ] && [ -n "$review" ] && [ -n "$master" ] || die "--branch --plan --review --master 필수"
    if [ -f "$sj" ] && [ -f "$sd/phase" ]; then
      cur=$(json_get "$sj" phase)
      case "$cur" in DONE|HALT|"") ;; *) die "이미 진행 중(phase=$cur). phase.sh status 로 확인하거나 set HALT 뒤에 init." ;; esac
    fi
    mkdir -p "$sd"
    # 같은 이슈를 다시 시작해도 이전 패킷·판정과 번호가 겹치지 않게 seq를 이어 간다
    seq0=$(max_seq "$(gates_dir "$PWD")/$issue")
    [ -z "$base" ] && [ -f "$sd/base" ] && base=$(cat "$sd/base")
    [ -z "$base" ] && base=$(cfg_base "$PWD")
    base=$(norm_base "$base" "$PWD") || exit 1
    jq -n --arg issue "$issue" --arg branch "$branch" --arg plan "$plan" --arg review "$review" \
          --arg master "$master" --arg wt "$wt" --arg base "$base" --arg ts "$(now_iso)" \
          --argjson seq "$seq0" \
          '{issue:$issue, branch:$branch, base:$base, phase:"INIT", redSha:"", greenSha:"", gateSeq:$seq, planPath:$plan, reviewSession:$review, masterSession:$master, worktree:$wt, updatedAt:$ts}' > "$sj"
    printf 'INIT\n' > "$sd/phase"
    if [ -f "$sd/sweep-pending" ]; then
      echo "경고: 이전 이슈($(cat "$sd/sweep-pending"))의 메모리 정리를 하지 않았다 — 그 이슈의 진행 메모리를 지금 정리한다" >&2
      log "memory-sweep skipped: $(cat "$sd/sweep-pending")"
    fi
    rm -f "$sd/waiting" "$sd/stop-blocks" "$sd/frozen-paths" "$sd/frozen-specs" "$sd/sweep-pending"
    log "init issue=$issue branch=$branch base=$base master=$master review=$review gateSeq=$seq0"
    echo "초기화: $sd (issue $issue, INIT, base $base)"
    ;;
  set)
    need; new=${1:-}; [ -n "$new" ] || usage; shift
    known "$new" || die "모르는 단계: $new ($PHASES)"
    force=0; note=""; vref=""; vnote=""; fnote=""; fline=""; fuse=""
    while [ $# -gt 0 ]; do case "$1" in --force) force=1; shift ;; --note) val "$@"; note=$2; shift 2 ;; --verdict) val "$@"; vref=$2; shift 2 ;; *) die "모르는 인수 $1" ;; esac; done
    cur=$(json_get "$sj" phase)
    if [ $force -eq 1 ]; then
      [ -n "$vref" ] || die "--force는 --verdict <NN>과 함께만 — 검토 세션의 판정에 「FORCE: ${cur}→${new}」 줄이 있어야 한다"
      force_ok "$vref" "${cur}→$new"
    else
      [ -z "$vref" ] || die "--verdict는 --force와 함께만 쓴다(게이트 판정은 이번 seq에서 자동으로 찾는다)"
      if [ "$cur" = HALT ] || ! allowed "$cur" "$new"; then
        die "전이 거부: $cur → $new (허용 전이가 아니다. 검토 세션이 허가했으면 --force --verdict <NN>)"
      fi
      case "$cur" in GATE1|GATE2|GATE3|RED_REOPEN) [ "$new" = HALT ] || gate_exit "$cur" "$new" ;; esac
      if [ "$cur" = RED_REOPEN ]; then case "$new" in GREEN|REFACTOR|REVIEW)
        from=$(json_get "$sj" reopenFrom); back=$(reopen_return "$from")
        [ -n "$back" ] || die "재개정 출발 단계를 모른다(reopenFrom 없음) — 검토 세션 판정의 FORCE 줄로 --force --verdict <NN>"
        [ "$new" = "$back" ] || die "기각 뒤에는 출발 단계($from)의 작업 단계 $back 로 돌아간다(게이트를 건너뛰지 않는다): $new 거부"
      ;; esac; fi
    fi
    if [ "$cur" = INIT ] && [ "$new" = RED ]; then
      [ -f "$(issue_gd)/precheck.md" ] || die "착수 전 검색 기록이 없다 — precheck.sh $(json_get "$sj" issue) <검색어…> (검색할 수 없으면 --unavailable \"<사유>\")"
    fi
    needs_testdiff "$cur" "$new" && check_frozen
    # GATE1에 들어갈 때 동결 범위를 찍는다(이슈별 목록이 있으면 그것, 없으면 설정 testGlobs).
    # 동결 중의 판정(훅·testdiff·전이 검사)은 설정이 아니라 이 스냅숏을 쓰고, GATE1 패킷이 이것을 싣는다.
    if [ "$new" = GATE1 ]; then
      if fl=$(frozen_list "$PWD"); then specs=$(grep -v '^[[:space:]]*$' "$fl"); else specs=$(cfg "$PWD" '.testGlobs[]?'); fi
      [ -n "$specs" ] || die "동결 범위가 비었다 — 설정 testGlobs나 phase.sh freeze set으로 정한 뒤 GATE1"
    fi
    sha=$(head_sha)
    ored=$(json_get "$sj" redSha)
    if [ "$new" = GATE1 ] && [ -n "$ored" ] && [ "$ored" != "$sha" ]; then
      log "redSha $ored → $sha note=GATE1 재설정${note:+ $note}${fnote:+ FORCED}"
    fi
    json_update "$sj" --arg p "$new" --arg ts "$(now_iso)" --arg sha "$sha" '
      .phase=$p | .updatedAt=$ts
      | (if $p=="GATE1" then .redSha=$sha else . end)
      | (if $p=="GATE2" then .greenSha=$sha else . end)
      | (if $p=="RED_REOPEN" then .reopenFrom=$from else . end)' --arg from "$cur" || die "session.json 갱신 실패"
    printf '%s\n' "$new" > "$sd/phase"
    if [ "$new" = GATE1 ]; then printf '%s\n' "$specs" > "$sd/frozen-specs"; elif [ "$new" = RED ]; then rm -f "$sd/frozen-specs"; fi
    [ -n "$fline" ] && { mkdir -p "$(dirname "$fuse")"; printf '%s\n' "$fline" >> "$fuse"; }
    log "${cur}→${new} head=${sha}${vnote:+ $vnote}${note:+ note=$note}${fnote:+ $fnote}"
    rm -f "$sd/waiting" "$sd/stop-blocks"
    echo "$cur → $new (HEAD $sha)"
    # 이슈가 끝나면(DONE·HALT) 진행 메모리를 정리한다 — 기록의 정본은 상태 루트(session.json·log·gates/)다.
    case "$new" in
      DONE|HALT)
        json_get "$sj" issue > "$sd/sweep-pending"
        echo "메모리 정리 대기: 이 이슈의 진행 메모리(issue-$(json_get "$sj" issue)-*)를 정리한다 — 교훈은 지우기 전에 장치·규칙 후보로 보이고, 끝나면 phase.sh swept \"<요약>\" (tdd 스킬 「DONE 뒤 메모리 정리」)" ;;
      *) rm -f "$sd/sweep-pending" ;;
    esac
    ;;
  wait)
    need; kind=${1:-}; [ $# -gt 0 ] && shift; desc=${1:-}
    okk=0; for k in $WAITS; do [ "$k" = "$kind" ] && okk=1; done
    [ $okk -eq 1 ] || die "대기 사유는 정해진 값만: $WAITS — 예) phase.sh wait resource \"검사 자원 승인\""
    cur=$(json_get "$sj" phase)
    case "$cur" in
      DONE|HALT) [ -f "$sd/sweep-pending" ] || { echo "대기 선언 불필요: $cur 는 원래 멈춰도 되는 단계다"; exit 0; } ;;   # 메모리 정리 중 사용자 선택을 기다릴 때는 받는다
      GATE1|GATE2|GATE3|RED_REOPEN|PR) echo "대기 선언 불필요: $cur 는 원래 멈춰도 되는 단계다"; exit 0 ;;
    esac
    printf '%s %s\n' "$kind" "$desc" > "$sd/waiting"; log "wait: $kind${desc:+ $desc}"; echo "대기 선언: $kind${desc:+ — $desc}"
    ;;
  base)
    need; nb=$(norm_base "${1:?새 base}" "$PWD") || exit 1; ob=$(json_get "$sj" base)
    git -C "$PWD" rev-parse --verify -q --end-of-options "$nb" >/dev/null || die "$nb 가 없다(fetch 먼저)"
    json_update "$sj" --arg b "$nb" --arg ts "$(now_iso)" '.base=$b | .updatedAt=$ts' || die "session.json 갱신 실패"
    log "base $ob → $nb"; echo "base: $ob → $nb"
    ;;
  redsha)
    need; ns=${1:-}; [ -n "$ns" ] || usage; shift
    note=""; force=0; vref=""; fnote=""; fline=""; fuse=""
    while [ $# -gt 0 ]; do case "$1" in --note) val "$@"; note=$2; shift 2 ;; --force) force=1; shift ;; --verdict) val "$@"; vref=$2; shift 2 ;; *) die "모르는 인수 $1" ;; esac; done
    [ -n "$note" ] || die "--note 필수(예: \"merge origin/main\")"
    full=$(git -C "$PWD" rev-parse --verify -q --end-of-options "$ns^{commit}") || die "커밋이 아니다: $ns"
    os=$(json_get "$sj" redSha); [ -n "$os" ] || die "redSha가 아직 없다(GATE1 이전)"
    if [ $force -eq 0 ]; then
      np=$(git -C "$PWD" rev-list --parents -n 1 "$full" | wc -w)
      [ "$np" -ge 3 ] || die "머지 커밋이 아니다: $full (다른 방법으로 옮겨야 하면 검토 세션 판정의 「FORCE: redsha」로 --force --verdict <NN>)"
      git -C "$PWD" merge-base --is-ancestor "$os" "$full" || die "이전 redSha $os 가 $full 의 조상이 아니다"
      # 합친 쪽(두 번째 이후 부모)은 base 브랜치의 커밋이어야 한다 — 다른 브랜치를 합쳐 기준점을 옮기지 못하게
      b=$(json_get "$sj" base)
      for p in $(git -C "$PWD" rev-list --parents -n 1 "$full" | cut -d' ' -f3-); do
        git -C "$PWD" merge-base --is-ancestor "$p" "$b" 2>/dev/null || die "합친 커밋 $p 가 base $b 에 없다(base를 fetch했는지 확인)"
      done
      # 머지 전 내 쪽(첫 부모)은 동결 경로를 바꾸지 않았어야 하고, 머지로 바뀐 동결 경로는 base 쪽 내용과 같아야 한다
      _fp=$(diff_frozen "$os" "$full^1") || die "동결 검사 불가(동결 대상 없음)"
      [ -z "$_fp" ] || die "기준점 이후 내 쪽 커밋이 동결 경로를 바꿨다 — redsha로 옮길 수 없다(RED_REOPEN 경로): $(printf '%s' "$_fp" | head -n 3 | tr '
' ' ')"
      base_side_only "$os" "$full" || die "머지 결과의 동결 경로가 base 쪽 내용과 다르다 — 합친 것 말고 바뀐 테스트가 있다"
    else
      [ -n "$vref" ] || die "redsha --force는 --verdict <NN>과 함께만 — 판정에 「FORCE: redsha」 줄이 있어야 한다"
      force_ok "$vref" redsha
      note="FORCED $note"
    fi
    json_update "$sj" --arg s "$full" --arg ts "$(now_iso)" '.redSha=$s | .updatedAt=$ts' || die "session.json 갱신 실패"
    [ -n "$fline" ] && { mkdir -p "$(dirname "$fuse")"; printf '%s\n' "$fline" >> "$fuse"; }
    log "redSha $os → $full note=$note${fnote:+ $fnote}"; echo "MERGE: old redSha=$os, new redSha=$full$([ $force -eq 1 ] && printf ' (FORCED)')"
    ;;
  freeze)
    need; sub=${1:-}; [ $# -gt 0 ] && shift; cur=$(json_get "$sj" phase)
    case "$sub" in
      show) if [ -s "$sd/frozen-paths" ]; then cat "$sd/frozen-paths"; else echo "(동결 목록 없음 — 설정 testGlobs 전체)"; fi ;;
      set|clear)
        case "$cur" in INIT|RED) ;; *) die "동결 목록은 INIT·RED에서만 바꾼다(지금 $cur) — 범위를 바꾸려면 RED_REOPEN" ;; esac
        if [ "$sub" = clear ]; then rm -f "$sd/frozen-paths"; log "freeze clear"; echo "동결 목록 삭제(testGlobs 전체)"; exit 0; fi
        f=${1:?목록 파일}; [ -f "$f" ] || die "파일 없음: $f"
        n=0
        while IFS= read -r l || [ -n "$l" ]; do
          [ -n "$l" ] || continue
          safe_rel "$l" && plain_path "$l" || die "저장소 안의 상대 경로(글롭)만: $l"
          case "/$l/" in */./*|*//*) die "./ · // 표기 불가: $l" ;; esac
          n=$((n+1))
        done < "$f"
        [ $n -gt 0 ] || die "목록이 비었다(전체 동결로 돌아가려면 freeze clear)"
        grep -v '^[[:space:]]*$' "$f" > "$sd/frozen-paths"
        log "freeze set ${n}개"; echo "동결 목록 ${n}개 — GATE1 패킷에 실린다" ;;
      *) usage ;;
    esac
    ;;
  swept)
    need; sum=${1:-}
    if [ ! -f "$sd/sweep-pending" ]; then echo "메모리 정리 대기 없음"; exit 0; fi
    [ -n "$sum" ] || die "정리 요약이 필요하다 — 예) phase.sh swept \"진행 메모리 2개 삭제, 교훈 1개 → 실패 대장 후보\""
    log "memory-swept: $sum (issue $(cat "$sd/sweep-pending"))"; rm -f "$sd/sweep-pending" "$sd/stop-blocks"
    echo "메모리 정리 기록: $sum"
    ;;
  get) need; cat "$sd/phase" ;;
  show) need; jq . "$sj" ;;
  status)
    need; jq . "$sj"
    issue=$(json_get "$sj" issue); gd="$(gates_dir "$PWD")/$issue"
    echo "--- gates/$issue"; ls -1 "$gd" 2>/dev/null || echo "(없음)"
    echo "--- log 마지막 5줄"; tail -n 5 "$sd/log" 2>/dev/null
    ;;
  clear)
    need; cur=$(json_get "$sj" phase)
    [ ! -f "$sd/sweep-pending" ] || die "메모리 정리가 남았다 — 정리하고 phase.sh swept \"<요약>\"(진행 메모리가 없었으면 \"없음\") 뒤에 clear"
    case "$cur" in DONE|HALT) rm -f "$sd/phase" "$sd/waiting" "$sd/stop-blocks"; log "clear"; echo "phase 파일 삭제(session.json·log 보존)";;
      *) die "DONE/HALT에서만 clear 가능(현재 $cur)" ;; esac
    ;;
  *) usage ;;
esac
