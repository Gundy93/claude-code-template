#!/bin/sh
# PostToolUse(Read) 훅 — 자동 메모리 폴더의 토픽 파일을 읽은 날짜를 상태 폴더에 남긴다.
# memory-budget.sh가 「오래 읽히지 않은 feedback」을 고를 때 쓴다. 출력은 없고, 무슨 일이 있어도 exit 0.
. "$(dirname "$0")/memory-lib.sh"
command -v jq >/dev/null 2>&1 || exit 0
input=$(cat 2>/dev/null) || exit 0
f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null) || exit 0
[ -n "$f" ] || exit 0
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
tp=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null)
md=$(memory_dir "${cwd:-$PWD}" "$tp") || exit 0
case "$f" in "$md"/*.md) ;; *) exit 0 ;; esac
case "$f" in *'
'*|*'	'*) exit 0 ;; esac   # 기록은 한 줄에 하나
mkdir -p "$ST" 2>/dev/null || exit 0
mark_since
printf '%s\t%s\n' "$(date +%s)" "$f" >> "$ST/reads.tsv" 2>/dev/null
# 커지면 파일마다 마지막 읽기 한 줄로 줄인다
if [ "$(wc -l < "$ST/reads.tsv" 2>/dev/null | tr -d ' ')" -gt 2000 ] 2>/dev/null; then
  awk -F '\t' '{ t[$2] = $1 } END { for (p in t) printf "%s\t%s\n", t[p], p }' "$ST/reads.tsv" > "$ST/reads.tsv.tmp" 2>/dev/null && mv "$ST/reads.tsv.tmp" "$ST/reads.tsv"
fi
exit 0
