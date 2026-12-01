#!/bin/sh
# 게이트 패킷·판정 파일을 만들고 검사한다. cwd 기준 상태를 읽는다.
#   gate.sh prepare <GATE1|GATE2|GATE3|RED_REOPEN> [--resend]   패킷 뼈대(머리·시각·base 대조·numstat·동결 검사 자동)
#   gate.sh check <패킷>                    뼈대의 자리표시가 남았으면 실패(1) — 남은 줄을 보인다
#   gate.sh verdict-template <issue> <NN>   판정 뼈대(머리·패킷 해시·시각)를 <NN>-verdict.md로 만든다 — 검토 세션용
#   gate.sh verdict-check <판정 파일>        형식 검사. 통과하면 값(APPROVED 등)을 출력
#   gate.sh path <NN> <GATE|verdict|pr-body> [issue] | last [issue] | status | now   (cwd 저장소의 패킷 폴더 기준)
# 패킷 선택은 수정 시각이 아니라 seq(NN) 순서다.
set -u
. "$(dirname "$0")/lib.sh"
sd=$(state_dir "$PWD"); sj="$sd/session.json"
need() { [ -f "$sj" ] && [ -f "$sd/phase" ] || die "활성 상태 없음: $sd"; }
# 이슈의 패킷 목록(seq 오름차순) — 파일 이름이 NN-<GATE>.md
GD=$(gates_dir "$PWD" 2>/dev/null) || GD=""
packets() { d="$GD/$1"; [ -d "$d" ] || return 0; ls -1 "$d" | grep -E '^[0-9]+-(GATE[123]|RED_REOPEN)\.md$' | sort -n | sed "s#^#$d/#"; }
VALUES="APPROVED CHANGES_REQUESTED RED_REOPEN_APPROVED REJECTED"

# 뼈대 자리표시 검사 — 남은 줄을 「줄번호: 내용 (사유)」로 출력하고, 있으면 1
placeholders() {
  awk '
    function hit(why) { printf "%d: %s  (%s)\n", NR, $0, why; bad = 1 }
    pend && !/^\|/ { printf "%d: (빈 표)  (표에 행이 없다 — 해당 없으면 「없음」 행을 쓴다)\n", NR - 1; bad = 1 }
    { pend = 0 }
    /^\| --- / { pend = 1 }
    $0 == "(한 문단)" { hit("뼈대 문단") }
    $0 == "- `…` → …" { hit("실행한 명령 자리") }
    $0 == "- (없으면 「없음」)" { hit("없으면 「없음」") }
    /^- 크기: 파일 N개/ || /<path>/ || / M줄\(/ || /제외: …/ { hit("크기 자리") }
    /^- (대상 테스트|왜 틀렸나\(스펙 인용\)|제안 수정|영향 수용 기준|대안\(테스트를 유지할 때 구현 방식\)):[[:space:]]*$/ { hit("재개정 요청 칸") }
    /^\(base .* 해석 실패/ { hit("base 해석 실패 — fetch 뒤 --resend") }
    /^VERDICT: </ { hit("판정 값 미선택") }
    END { if (pend) { printf "%d: (빈 표)  (표에 행이 없다)\n", NR; bad = 1 } exit bad }' "$1"
}

cmd=${1:-}; [ $# -gt 0 ] && shift
case "$cmd" in
  prepare)
    need; gate=${1:-}; [ $# -gt 0 ] && shift
    case "$gate" in GATE1|GATE2|GATE3|RED_REOPEN) ;; *) die "GATE1|GATE2|GATE3|RED_REOPEN" ;; esac
    resend=0; [ "${1:-}" = "--resend" ] && resend=1
    issue=$(json_get "$sj" issue)
    if [ $resend -eq 1 ]; then   # 같은 seq·같은 게이트의 판정 전 패킷만 다시 만든다(다른 게이트 패킷을 지난 판정에 붙이지 못하게)
      s0=$(json_get "$sj" gateSeq); case "$s0" in ''|*[!0-9]*) s0=0 ;; esac; n0=$(printf '%02d' "$s0")
      [ -f "$GD/$issue/$n0-$gate.md" ] || die "--resend는 이번 seq($n0)의 $gate 패킷이 있을 때만 — 새 게이트는 --resend 없이"
      [ ! -e "$GD/$issue/$n0-verdict.md" ] || die "seq $n0 은 이미 판정됐다 — 새 seq로 보낸다(--resend 없이)"
    fi
    cfgbase=$(cfg_base "$PWD")
    basebr=$(json_get "$sj" base); [ -n "$basebr" ] || basebr=$cfgbase
    # base 원격 대조 — 낡은 ref로 센 numstat을 보내지 않는다
    fr=$(sh "$(dirname "$0")/fresh-ref.sh" "$basebr" 2>&1); frc=$?
    case $frc in
      0) fresh="최신($(printf '%s' "$fr" | awk '{print substr($3,1,8)}'))" ;;
      1) die "base $basebr 가 원격과 다르다(fetch 뒤에도): $fr" ;;
      *) fresh="확인 불가 — $(printf '%s' "$fr" | head -n 1)" ;;
    esac
    lock "$sd/.lock"
    seq=$(json_get "$sj" gateSeq); case "$seq" in ''|*[!0-9]*) seq=0 ;; esac
    if [ $resend -eq 0 ]; then
      m=$(max_seq "$GD/$issue"); [ "$m" -gt "$seq" ] && seq=$m   # 폴더에 이미 있는 번호는 다시 쓰지 않는다
      seq=$((seq+1))
      json_update "$sj" --argjson s "$seq" '.gateSeq=$s' || { unlock "$sd/.lock"; die "session.json 갱신 실패"; }
    fi
    unlock "$sd/.lock"
    nn=$(printf '%02d' "$seq"); gd="$GD/$issue"; mkdir -p "$gd"; out="$gd/$nn-$gate.md"
    branch=$(json_get "$sj" branch); wt=$(json_get "$sj" worktree); red=$(json_get "$sj" redSha); plan=$(json_get "$sj" planPath); master=$(json_get "$sj" masterSession)
    head=$(git -C "$PWD" rev-parse HEAD 2>/dev/null || echo "")
    case "$gate" in GATE1) tr="RED→GREEN";; GATE2) tr="GREEN→REFACTOR";; GATE3) tr="REVIEW→PR 발행";; RED_REOPEN) tr="→RED 재개정";; esac
    base=$(git -C "$PWD" merge-base --end-of-options "$basebr" HEAD 2>/dev/null) || base=""
    basetip=$(git -C "$PWD" rev-parse --short "$basebr" 2>/dev/null || echo "?")
    hf=$(cfg "$PWD" '.sizeHint.files'); hl=$(cfg "$PWD" '.sizeHint.lines')
    {
      printf 'MSTDD %s %s seq=%s master=%s resend=%s\n' "$gate" "$issue" "$nn" "$master" "$resend"
      printf '# 이슈 %s · %s · 브랜치 %s\n' "$issue" "$tr" "$branch"
      printf -- '- 작성 시각: %s\n' "$(now_local)"
      printf -- '- 워크트리: %s · HEAD: %s · RED sha: %s · 계획: %s\n' "$wt" "$head" "${red:-없음}" "$plan"
      printf -- '- base: %s @ %s (merge-base %s)%s\n' "$basebr" "$basetip" "$(printf %.8s "${base:-?}")" "$([ "$basebr" = "$cfgbase" ] || printf ' · 스택 PR — 선행 브랜치 기준으로 센다')"
      printf -- '- base 대조: %s\n' "$fresh"
      hist=$(awk '/  init issue=/{b=""} /redSha .* → /{b=b $0 "\n"} END{printf "%s", b}' "$sd/log" 2>/dev/null)
      if [ -n "$hist" ]; then printf -- '- RED sha 이력(이번 시작 이후):\n'; printf '%s' "$hist" | sed 's/^/  - /'; fi
      if [ -n "$red" ] && [ "$gate" != GATE1 ]; then
        td=$(sh "$(dirname "$0")/testdiff.sh" -C "$PWD" 2>&1 | head -n 1)
        printf -- '- 동결 검사: %s\n' "$td"
      fi
      printf -- '- 패킷 파일: %s\n\n' "$out"
      printf '## 무엇을 검토하나\n\n(한 문단)\n\n'
      if [ "$gate" = GATE1 ]; then
        printf '## 동결 범위\n\n'
        if frozen_list "$PWD" >/dev/null; then printf '이슈별 동결 목록(설정 testGlobs 대신 이것만 동결):\n\n'; else printf '설정 testGlobs 전체:\n\n'; fi
        frozen_specs "$PWD" | sed 's/^/- /'   # GATE1 진입 때 찍은 스냅숏 — 판정이 이 범위를 승인한다
        printf '\n'
      fi
      case "$gate" in GATE1|GATE3)
        printf '## 착수 전 검색(중복 이슈·기존 PR)\n\n'
        if [ "$gate" = GATE3 ]; then sh "$(dirname "$0")/precheck.sh" "$issue" >/dev/null 2>&1 || true; fi   # 발행 직전 다시 찾는다
        if [ -f "$gd/precheck.md" ]; then sed '1d' "$gd/precheck.md"; else printf -- '- precheck 기록 없음\n'; fi
        printf '\n' ;;
      esac
      printf '## 테스트 목록 (계획 줄 매핑)\n\n| 테스트 | 파일 | 계획 줄 | 수용 기준 | 상태 |\n| --- | --- | --- | --- | --- |\n\n'
      printf '## 실행한 명령과 결과\n\n- `…` → …\n\n'
      printf '## 변경 파일 (git diff --numstat %s..HEAD)\n\n```\n' "${base:-?}"
      if [ -n "$base" ]; then git -C "$PWD" diff --numstat "$base"..HEAD 2>/dev/null
      else printf '(base %s 해석 실패 — fetch 뒤 --resend로 다시 만든다)\n' "$basebr"; fi
      printf '```\n'
      if [ -n "$red" ] && [ "$gate" != GATE1 ]; then
        printf '\n### RED 이후 (git diff --numstat %s..HEAD)\n\n```\n' "$red"
        git -C "$PWD" diff --numstat "$red"..HEAD 2>/dev/null
        printf '```\n'
      fi
      printf '\n## 열린 질문·가정\n\n- (없으면 「없음」)\n\n'
      case "$gate" in
        GATE3) printf '## 사전 리뷰 결과와 해결\n\n| R-# | 등급 | 내용 | 해결(커밋 sha / 사유) |\n| --- | --- | --- | --- |\n\n- PR 본문 드라이런: %s/%s-pr-body.md\n- 크기: 파일 N개(참고 %s) · 최대 파일 <path> M줄(참고 %s) · 제외: …\n' "$gd" "$nn" "${hf:-없음}" "${hl:-없음}" ;;
        RED_REOPEN) printf '## 재개정 요청\n\n- 대상 테스트:\n- 왜 틀렸나(스펙 인용):\n- 제안 수정:\n- 영향 수용 기준:\n- 대안(테스트를 유지할 때 구현 방식):\n' ;;
      esac
    } > "$out"
    echo "$out"
    ;;
  check)
    f=${1:?패킷 파일}; [ -f "$f" ] || die "파일 없음: $f"
    if placeholders "$f"; then echo "OK: $f"; else echo "자리표시가 남았다 — 채운 뒤 다시: $f" >&2; exit 1; fi
    ;;
  verdict-template)
    issue=${1:?issue}; nn=${2:?NN}
    valid_id "$issue" || die "이슈 형식: $issue"
    case "$nn" in ''|*[!0-9]*) die "NN은 숫자: $nn" ;; esac
    [ -n "$GD" ] || die "git 저장소 안에서 실행하라"
    nn=$(printf '%02d' "$(printf '%s' "$nn" | sed 's/^0*//; s/^$/0/')")
    pk=$(ls -1 "$GD/$issue" 2>/dev/null | grep -E "^$nn-(GATE[123]|RED_REOPEN)\.md$" | head -n 1)
    [ -n "$pk" ] || die "패킷이 없다: $GD/$issue/$nn-<GATE>.md"
    gate=${pk#"$nn"-}; gate=${gate%.md}
    v="$GD/$issue/$nn-verdict.md"; [ -e "$v" ] && die "이미 있다: $v (판정은 고쳐 쓰지 않는다 — 새 패킷에 새 판정)"
    active_state "$PWD" && die "마스터 워크트리에서는 판정을 만들 수 없다 — 검토 세션(main 워크트리)에서"
    placeholders "$GD/$issue/$pk" >/dev/null || die "패킷에 자리표시가 남았다 — 판정하지 말고 마스터에 되돌린다(gate.sh check $GD/$issue/$pk)"
    {
      printf 'MSTDD VERDICT %s seq=%s gate=%s packet=%s\n' "$issue" "$nn" "$gate" "$(file_hash "$GD/$issue/$pk")"
      printf 'VERDICT: <APPROVED | CHANGES_REQUESTED | RED_REOPEN_APPROVED | REJECTED 중 하나만 — 설명은 아래 절에>\n'
      printf -- '- 작성 시각: %s\n\n' "$(now_local)"
      printf '## 근거\n\n(한 문단)\n\n'
      printf '## 고칠 것·조건\n\n- (없으면 「없음」)\n\n'
      printf '## 승인 범위\n\n- (없으면 「없음」)\n'
    } > "$v"
    echo "$v"
    ;;
  verdict-check)
    v=${1:?판정 파일}; [ -f "$v" ] || die "판정 파일 없음: $v"
    h=$(head -n 1 "$v")
    issue=$(printf '%s' "$h" | sed -n 's/^MSTDD VERDICT \([A-Za-z0-9._-]*\) seq=[0-9][0-9]* gate=[A-Z0-9_]* packet=[0-9a-f]*$/\1/p')
    [ -n "$issue" ] || die "머리줄 형식: 「MSTDD VERDICT <이슈> seq=<NN> gate=<GATE> packet=<해시>」 — gate.sh verdict-template로 만든다: $h"
    nn=$(printf '%s' "$h" | sed 's/.* seq=\([0-9]*\) .*/\1/'); gate=$(printf '%s' "$h" | sed 's/.* gate=\([A-Z0-9_]*\) .*/\1/'); ph=${h##*packet=}
    [ "$(basename "$v")" = "$nn-verdict.md" ] || die "파일 이름과 seq가 다르다: $(basename "$v") / seq=$nn"
    n=$(grep -c '^VERDICT:' "$v"); [ "$n" -eq 1 ] || die "VERDICT: 줄은 하나여야 한다(지금 $n)"
    val=$(sed -n 's/^VERDICT: //p' "$v")
    ok=0; for x in $VALUES; do [ "$val" = "$x" ] && ok=1; done
    [ $ok -eq 1 ] || die "VERDICT 값은 $VALUES 중 하나만(설명·조건은 아래 절에): 「${val}」"
    placeholders "$v" >/dev/null || die "판정에 자리표시가 남았다: $v"
    pk="$(dirname "$v")/$nn-$gate.md"; [ -f "$pk" ] || die "판정이 가리키는 패킷이 없다: $pk"
    [ "$(file_hash "$pk")" = "$ph" ] || die "판정 뒤 패킷이 바뀌었다: $pk (새 seq로 다시 보낸다)"
    echo "$val"
    ;;
  path)
    nn=${1:?NN}; kind=${2:?GATE}; issue=${3:-}
    [ -n "$issue" ] || { need; issue=$(json_get "$sj" issue); }
    printf '%s/%s/%s-%s.md\n' "$GD" "$issue" "$nn" "$kind" ;;
  last)
    issue=${1:-}; [ -n "$issue" ] || { need; issue=$(json_get "$sj" issue); }
    packets "$issue" | tail -n 1 ;;
  status)
    need; issue=$(json_get "$sj" issue); gd="$GD/$issue"
    packets "$issue" | while IFS= read -r f; do
      nn=$(basename "$f" | cut -d- -f1)
      v="$gd/$nn-verdict.md"; if [ -f "$v" ]; then vv=$(grep -m1 '^VERDICT:' "$v"); else vv="(verdict 없음)"; fi
      printf '%s  %s\n' "$(basename "$f")" "$vv"
    done ;;
  now) now_local ;;
  *) sed -n '2,8p' "$0" | grep '^#'; exit 1 ;;
esac
