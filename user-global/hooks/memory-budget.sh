#!/bin/sh
# SessionStart 훅 — 개인 계층(사용자 전역 CLAUDE.md · 프로젝트 자동 메모리 MEMORY.md · CLAUDE.local.md)의
# 상시 로드 분량을 재고, feedback 메모리의 수명 규칙을 본다. 할 말이 있을 때만 additionalContext로 싣는다.
#   - 상한(기본 전역 60줄, 색인 60줄·줄당 300바이트, 합계 12KB)을 넘으면 정리 순서를 알린다. 자동으로 지우지 않는다.
#   - 장치 후보: frontmatter `recurred:`(교정 뒤 같은 실패가 다시 난 날짜 목록)가 있는 feedback — 처음 실패 + 재발 = 두 번.
#   - 삭제 후보: MEMHYG_STALE_DAYS(기본 60일) 동안 읽히지도 고쳐지지도 않은 feedback. 설치 뒤 그 기간이 지나야 고른다.
# 목록은 10개까지 보이고 나머지는 수만 적는다. 전역 CLAUDE.md의 @import·.claude/rules/는 세지 않는다. 무슨 일이 있어도 exit 0.
. "$(dirname "$0")/memory-lib.sh"
command -v jq >/dev/null 2>&1 || exit 0
input=$(cat 2>/dev/null) || input='{}'
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null) || cwd=""
tp=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null) || tp=""
[ -n "$cwd" ] || cwd=$PWD
GL=$(num "${MEMHYG_GLOBAL_LINES:-}" 60); IL=$(num "${MEMHYG_INDEX_LINES:-}" 60)
IW=$(num "${MEMHYG_INDEX_LINE_BYTES:-}" 300); TB=$(num "${MEMHYG_TOTAL_BYTES:-}" 12288); SD=$(num "${MEMHYG_STALE_DAYS:-}" 60)
MAXL=10
mark_since
over=""; total=0; parts=""
size() { num "$(wc -c < "$1" 2>/dev/null | tr -d ' ')" 0; }
cnt() { num "$(awk 'END { print NR }' "$1" 2>/dev/null)" 0; }   # 마지막 줄에 개행이 없어도 센다
# 목록을 MAXL개까지, 나머지는 「외 N개」
cap() { awk -v m="$MAXL" 'NF { n++; if (n <= m) print "- " $0 } END { if (n > m) print "- 외 " n - m "개" }'; }

g="$CH/CLAUDE.md"
if [ -f "$g" ]; then
  n=$(cnt "$g"); b=$(size "$g"); total=$((total + b)); parts="${parts} 전역 CLAUDE.md ${b}B"
  [ "$n" -gt "$GL" ] && over="${over}
- 전역 CLAUDE.md ${n}/${GL}줄"
fi
md=$(memory_dir "$cwd" "$tp") || md=""
if [ -n "$md" ] && [ -f "$md/MEMORY.md" ]; then
  n=$(cnt "$md/MEMORY.md"); b=$(size "$md/MEMORY.md"); total=$((total + b)); parts="${parts} · MEMORY.md ${b}B"
  [ "$n" -gt "$IL" ] && over="${over}
- MEMORY.md ${n}/${IL}줄"
  long=$(num "$(LC_ALL=C awk -v w="$IW" 'length($0) > w { c++ } END { print c + 0 }' "$md/MEMORY.md" 2>/dev/null)" 0)
  [ "$long" -gt 0 ] && over="${over}
- MEMORY.md에 ${IW}바이트를 넘는 색인 줄 ${long}개(한 줄에 하나, 세부는 토픽 파일로)"
fi
top=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || top=""
if [ -n "$top" ] && [ -f "$top/CLAUDE.local.md" ]; then b=$(size "$top/CLAUDE.local.md"); total=$((total + b)); parts="${parts} · CLAUDE.local.md ${b}B"; fi
[ "$total" -gt "$TB" ] && over="${over}
- 합계 ${total}/${TB}바이트(${parts# })"

dev=""; stale=""
if [ -n "$md" ] && [ -d "$md" ]; then
  tmp=$(mktemp -d 2>/dev/null) || tmp=""
  if [ -n "$tmp" ]; then
    # feedback 메모리와 재발 수 — 한 번의 awk로(파일마다 프로세스를 띄우지 않는다). CRLF·따옴표·끝 공백·블록 목록을 받는다
    find "$md" -maxdepth 1 -type f -name '*.md' ! -name MEMORY.md 2>/dev/null | sort > "$tmp/all"
    if [ -s "$tmp/all" ]; then
      tr '\n' '\0' < "$tmp/all" | xargs -0 awk '
        function val(s) { sub(/^[^:]*:[ \t]*/, "", s); sub(/[ \t]+$/, "", s); gsub(/^["\x27]|["\x27]$/, "", s); return s }
        function done() { if (fm && type == "feedback") printf "%s\t%d\n", FILENAME, rec; fm = 0 }
        FNR == 1 { type = ""; rec = 0; inrec = 0; fm = 0; head = 1 }
        { l = $0; sub(/\r$/, "", l) }
        head && FNR == 1 { if (l == "---") { fm = 1; next } else { head = 0; next } }
        head && fm && l == "---" { done(); head = 0; next }
        head && fm {
          t = l; sub(/^[ \t]+/, "", t)
          if (inrec && t ~ /^- /) { if (val("x:" substr(t, 3)) != "") rec++; next }
          inrec = 0
          if (t ~ /^type:/) type = val(t)
          else if (t ~ /^recurred:/) {
            v = val(t); gsub(/[][]/, "", v)
            if (v == "") inrec = 1
            else { k = split(v, a, ","); for (i = 1; i <= k; i++) { x = a[i]; gsub(/^[ \t"\x27]+|[ \t"\x27]+$/, "", x); if (x != "") rec++ } }
          }
        }' 2>/dev/null > "$tmp/fb"
      awk -F '\t' '$2 > 0 { n = $1; sub(/.*\//, "", n); print n "(재발 " $2 ")" }' "$tmp/fb" | cap > "$tmp/dev"
      [ -s "$tmp/dev" ] && dev="
$(cat "$tmp/dev")"
      # 삭제 후보: 설치 뒤 기간이 지났고, 기간 안에 고쳐지지도(mtime) 읽히지도(읽기 기록) 않은 feedback
      d1=$((SD > 0 ? SD - 1 : 0))
      if [ -n "$(find "$ST/since" -mtime +"$d1" 2>/dev/null)" ]; then
        find "$md" -maxdepth 1 -type f -name '*.md' -mtime +"$d1" 2>/dev/null > "$tmp/old"
        cut=$(( $(date +%s) - SD * 86400 ))
        awk -F '\t' -v c="$cut" '$1 > c { print $2 }' "$ST/reads.tsv" 2>/dev/null > "$tmp/recent"
        awk -F '\t' 'FILENAME == ARGV[1] { old[$0] = 1; next } FILENAME == ARGV[2] { rec[$0] = 1; next }
          ($1 in old) && !($1 in rec) { n = $1; sub(/.*\//, "", n); print n }' "$tmp/old" "$tmp/recent" "$tmp/fb" | cap > "$tmp/stale"
        [ -s "$tmp/stale" ] && stale="
$(cat "$tmp/stale")"
      fi
    fi
    rm -rf "$tmp"
  fi
fi

[ -n "$over$dev$stale" ] || exit 0
msg="memory-hygiene: 컨텍스트에는 지금 행동을 바꾸는 것만 둔다."
[ -n "$over" ] && msg="${msg}
개인 계층 상시 로드 분량이 상한을 넘었다:${over}
정리 순서 — ① 중복 합치기 ② 세부는 토픽 파일로(색인은 한 줄) ③ 아래 후보 처리 ④ 그래도 넘으면 사용자에게 뺄 것을 묻는다. 자동으로 지우지 않는다."
[ -n "$dev" ] && msg="${msg}
장치 후보(교정 뒤 같은 실패가 다시 난 feedback — 문장으로 막지 못했다):${dev}
→ 실패 카드 후보로 사용자에게 보인다. 장치가 생기면 그 메모리는 지운다."
[ -n "$stale" ] && msg="${msg}
삭제 후보(${SD}일 넘게 읽히지도 고쳐지지도 않은 feedback):${stale}
→ 사용자 확인을 받고 지운다. 아직 맞는 규칙이면 남긴다."
jq -n --arg m "$msg" '{hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:$m}}'
exit 0
