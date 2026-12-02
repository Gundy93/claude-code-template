#!/bin/sh
# 개인 계층 메모리 훅 회귀 테스트 — 가짜 Claude 홈·프로젝트 메모리를 만들어 훅 입력 JSON을 흘린다.
#   sh user-global/tests/memory-hooks.test.sh      (필요: jq)
set -u
H=$(cd "$(dirname "$0")/../hooks" && pwd -P)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export MEMHYG_CLAUDE_HOME="$T/claude" MEMHYG_STATE="$T/state"
unset MEMHYG_MEMORY_DIR MEMHYG_GLOBAL_LINES MEMHYG_INDEX_LINES MEMHYG_INDEX_LINE_BYTES MEMHYG_TOTAL_BYTES MEMHYG_STALE_DAYS 2>/dev/null
pass=0; fail=0
ok() { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
ng() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; sed 's/^/     /' "$T/err" 2>/dev/null | head -5; }
expect() { want=$1; name=$2; shift 2; "$@" >"$T/out" 2>"$T/err"; rc=$?; if [ "$rc" -eq "$want" ]; then ok "$name"; else ng "$name (rc=$rc, 기대 $want)"; fi; }
has() { if grep -q -- "$2" "$T/$1"; then ok "$3"; else ng "$3 ('$2' 없음: $(head -c 300 "$T/$1"))"; fi; }
hasnt() { if grep -q -- "$2" "$T/$1"; then ng "$3 ('$2' 있음)"; else ok "$3"; fi; }
empty() { if [ -s "$T/$1" ]; then ng "$2 (출력: $(head -c 200 "$T/$1"))"; else ok "$2"; fi; }
start() { jq -n --arg c "$1" --arg t "$2" '{hook_event_name:"SessionStart", source:"startup", cwd:$c, transcript_path:$t}' | sh "$H/memory-budget.sh"; }
readhook() { jq -n --arg c "$1" --arg t "$2" --arg f "$3" '{hook_event_name:"PostToolUse", tool_name:"Read", cwd:$c, transcript_path:$t, tool_input:{file_path:$f}}' | sh "$H/memory-read-log.sh"; }
lines() { i=0; while [ $i -lt "$1" ]; do echo "- 줄 $i"; i=$((i+1)); done; }
mem() { # mem <파일> <type> [recurred]
  { echo '---'; echo "name: ${1%.md}"; echo "description: 시험"; echo 'metadata:'; echo "  type: $2"; [ -n "${3:-}" ] && echo "  recurred: $3"; echo '---'; echo '본문'; } > "$M/$1"
}

P="$T/proj"; mkdir -p "$P"; git -C "$P" init -q
PD="$MEMHYG_CLAUDE_HOME/projects/proj"; M="$PD/memory"; TR="$PD/sess.jsonl"
mkdir -p "$M"; : > "$TR"
lines 10 > "$MEMHYG_CLAUDE_HOME/CLAUDE.md"
lines 5 > "$M/MEMORY.md"
mem a-feedback.md feedback

echo "# 상시 로드 분량 (b)"
expect 0 "상한 안이면 통과" start "$P" "$TR"
empty out "상한 안이면 아무것도 싣지 않는다(컨텍스트에 지금 행동을 바꾸는 것만)"
lines 61 > "$MEMHYG_CLAUDE_HOME/CLAUDE.md"
expect 0 "전역 CLAUDE.md 상한 초과도 실패가 아니라 알림" start "$P" "$TR"
has out 'additionalContext' "알림은 additionalContext로"
has out '전역 CLAUDE.md 61/60줄' "전역 줄 수와 상한"
has out '자동으로 지우지 않는다' "자동 삭제 없음 명시"
lines 10 > "$MEMHYG_CLAUDE_HOME/CLAUDE.md"
lines 61 > "$M/MEMORY.md"
expect 0 "MEMORY.md 줄 상한" start "$P" "$TR"
has out 'MEMORY.md 61/60줄' "색인 줄 수"
lines 5 > "$M/MEMORY.md"; printf -- '- %0400d\n' 0 >> "$M/MEMORY.md"
expect 0 "긴 색인 줄" start "$P" "$TR"
has out '300바이트를 넘는 색인 줄 1개' "긴 줄 수"
lines 5 > "$M/MEMORY.md"
expect 0 "환경 변수로 상한 조정" env MEMHYG_GLOBAL_LINES=5 sh -c 'jq -n --arg c "$1" --arg t "$2" "{cwd:\$c, transcript_path:\$t}" | sh "$3/memory-budget.sh"' _ "$P" "$TR" "$H"
has out '전역 CLAUDE.md 10/5줄' "상한 환경 변수"
lines 10 > "$P/CLAUDE.local.md"
expect 0 "CLAUDE.local.md도 합계에" env MEMHYG_TOTAL_BYTES=100 sh -c 'jq -n --arg c "$1" --arg t "$2" "{cwd:\$c, transcript_path:\$t}" | sh "$3/memory-budget.sh"' _ "$P" "$TR" "$H"
has out '합계 ' "합계 바이트"
has out 'CLAUDE.local.md' "로컬 파일을 합계 항목에"
rm "$P/CLAUDE.local.md"

echo "# feedback 수명 (c)"
mem b-recur.md feedback "2026-11-24, 2026-11-25"
mem c-norecur.md feedback ""
expect 0 "재발한 feedback" start "$P" "$TR"
has out 'b-recur.md(재발 2)' "교정 뒤 재발한 feedback은 장치 후보"
hasnt out 'c-norecur' "재발 없는 feedback은 후보 아님"
mem d-old.md feedback; touch -t 202601010000 "$M/d-old.md"
expect 0 "설치 직후" start "$P" "$TR"
hasnt out 'd-old.md' "설치 직후에는 오래된 feedback을 한꺼번에 후보로 올리지 않는다(설치 시각이 기준)"
touch -t 202601010000 "$MEMHYG_STATE/since"
mem e-oldproj.md project; touch -t 202601010000 "$M/e-oldproj.md"
expect 0 "오래 안 읽힌 feedback" start "$P" "$TR"
has out '삭제 후보' "삭제 후보 절"
has out 'd-old.md' "60일 넘게 안 읽힌 feedback"
hasnt out 'e-oldproj' "feedback이 아닌 메모리는 수명 규칙 밖"
expect 0 "메모리 파일 읽기 기록" readhook "$P" "$TR" "$M/d-old.md"
empty out "읽기 기록 훅은 조용하다"
expect 0 "읽힌 뒤" start "$P" "$TR"
hasnt out 'd-old.md' "읽힌 feedback은 삭제 후보에서 빠진다"
expect 0 "메모리 밖 파일 읽기" readhook "$P" "$TR" "$P/README.md"
grep -q "$P/README.md" "$MEMHYG_STATE"/reads.tsv 2>/dev/null && ng "메모리 밖 파일을 기록함" || ok "메모리 밖 파일은 기록하지 않는다"
rm "$M/b-recur.md" "$M/d-old.md"
expect 0 "후보 없음" start "$P" "$TR"
empty out "후보도 초과도 없으면 조용하다"

echo "# 이식성·경계"
mkdir -p "$T/gnubin"; cat > "$T/gnubin/stat" <<'EOF'
#!/bin/sh
# GNU stat 흉내 — -f는 파일시스템 정보(인수 없는 플래그), -c는 형식
case "$1" in -f) echo "  File: \"$3\""; echo "    ID: 0 Namelen: 255"; exit 1 ;; -c) /usr/bin/stat -f %m "$3" 2>/dev/null || command stat -c %Y "$3"; exit $? ;; esac
exit 1
EOF
chmod +x "$T/gnubin/stat"
mem f-old.md feedback; touch -t 202601010000 "$M/f-old.md"
expect 0 "GNU stat에서도 exit 0" env PATH="$T/gnubin:$PATH" sh -c 'jq -n --arg c "$1" --arg t "$2" "{cwd:\$c, transcript_path:\$t}" | sh "$3/memory-budget.sh"' _ "$P" "$TR" "$H"
has out 'f-old.md' "GNU stat에서도 삭제 후보"
expect 0 "STALE_DAYS 앞자리 0" env MEMHYG_STALE_DAYS=08 sh -c 'jq -n --arg c "$1" --arg t "$2" "{cwd:\$c, transcript_path:\$t}" | sh "$3/memory-budget.sh"' _ "$P" "$TR" "$H"
has out '(8일' "08은 8일"
expect 0 "끝 슬래시 지정 위치" env MEMHYG_MEMORY_DIR="$M/" sh -c 'jq -n --arg c "$1" --arg f "$2" "{cwd:\$c, tool_input:{file_path:\$f}}" | sh "$3/memory-read-log.sh"' _ "$P" "$M/f-old.md" "$H"
grep -q "	$M/f-old.md\$" "$MEMHYG_STATE/reads.tsv" && ok "끝 슬래시가 있어도 읽기 기록" || ng "끝 슬래시 읽기 기록 없음"
rm "$M/f-old.md"
{ printf -- '---\r\nname: g\r\nmetadata:\r\n  type: feedback\r\n  recurred: 2026-11-01, 2026-11-02\r\n---\r\n본문\r\n'; } > "$M/g-crlf.md"
{ echo '---'; echo 'type: "feedback"'; echo 'recurred: "2026-11-01, 2026-11-02"  '; echo '---'; } > "$M/h-quoted.md"
{ echo '---'; echo 'metadata:'; echo '  type: feedback'; echo '  recurred:'; echo '    - 2026-11-01'; echo '    - 2026-11-02'; echo '---'; } > "$M/i-block.md"
expect 0 "frontmatter 변형" start "$P" "$TR"
has out 'g-crlf.md(재발 2)' "CRLF frontmatter"
has out 'h-quoted.md(재발 2)' "따옴표·끝 공백"
has out 'i-block.md(재발 2)' "YAML 블록 목록"
rm "$M/g-crlf.md" "$M/h-quoted.md" "$M/i-block.md"
lines 60 > "$M/MEMORY.md"; printf -- '- 마지막 줄 개행 없음' >> "$M/MEMORY.md"
expect 0 "마지막 줄 개행 없음" start "$P" "$TR"
has out 'MEMORY.md 61/60줄' "개행 없는 마지막 줄도 센다"
lines 5 > "$M/MEMORY.md"
chmod 000 "$MEMHYG_CLAUDE_HOME/CLAUDE.md"
expect 0 "읽을 수 없는 파일에도 exit 0" start "$P" "$TR"
chmod 644 "$MEMHYG_CLAUDE_HOME/CLAUDE.md"
mkdir -p "$T/many"; i=0; while [ $i -lt 300 ]; do { echo '---'; echo 'metadata:'; echo '  type: feedback'; echo '  recurred: 2026-11-01'; echo '---'; } > "$T/many/m$i.md"; touch -t 202601010000 "$T/many/m$i.md"; i=$((i+1)); done
t0=$(date +%s); env MEMHYG_MEMORY_DIR="$T/many" sh -c 'jq -n --arg c "$1" "{cwd:\$c}" | sh "$2/memory-budget.sh"' _ "$P" "$H" > "$T/out" 2>"$T/err"; t1=$(date +%s)
[ $((t1 - t0)) -le 2 ] && ok "메모리 파일 300개를 2초 안에" || ng "300개에 $((t1 - t0))초"
has out '외 290개' "후보 목록은 10개까지 보이고 나머지는 수만"
[ "$(grep -o 'm[0-9]*\.md' "$T/out" | wc -l | tr -d ' ')" -le 20 ] && ok "목록이 컨텍스트를 채우지 않는다" || ng "목록이 너무 길다"

echo "# 메모리 위치"
expect 0 "MEMHYG_MEMORY_DIR 우선" env MEMHYG_MEMORY_DIR="$M" MEMHYG_INDEX_LINES=2 sh -c 'jq -n --arg c "$1" "{cwd:\$c}" | sh "$2/memory-budget.sh"' _ "$P" "$H"
has out 'MEMORY.md 5/2줄' "지정 위치의 색인을 잰다"
mkdir -p "$T/other"; git -C "$T/other" init -q
expect 0 "메모리를 못 찾으면 전역만 재고 넘어간다" env MEMHYG_GLOBAL_LINES=5 sh -c 'jq -n --arg c "$1" "{cwd:\$c, transcript_path:\"/nonexistent/x.jsonl\"}" | sh "$2/memory-budget.sh"' _ "$T/other" "$H"
has out '전역 CLAUDE.md 10/5줄' "전역은 잰다"
hasnt out 'MEMORY.md' "없는 색인은 말하지 않는다"
expect 0 "깨진 입력에도 세션을 막지 않는다" sh -c 'echo "not json" | sh "$1/memory-budget.sh"' _ "$H"
expect 0 "깨진 입력 — 읽기 기록" sh -c 'echo "not json" | sh "$1/memory-read-log.sh"' _ "$H"

echo
echo "결과: 통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
