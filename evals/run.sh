#!/bin/sh
# 평가 과제를 실행하고 채점한다. POSIX sh. 자세한 설명은 evals/README.md.
#
#   sh evals/run.sh [옵션] <과제>...
#     <과제>: evals/ 기준 경로(예: pr-reviewer/01-account-auth) 또는 과제 폴더 경로
#
# 옵션
#   --model <m>            claude --model 값(기본 opus)
#   --effort <e>           low|medium|high|xhigh|max. 에이전트 과제면 작업 공간에 설치하는 에이전트
#                          정의의 frontmatter effort도 이 값으로 바꾼다(frontmatter가 세션 effort를 덮기 때문).
#   --variant <v>          expected.json의 variants 중 하나(과제 파일·프로필·채점 덮어쓰기)
#   --out <dir>            결과 루트. 기본: 실제 실행은 evals/results/<YYYY-MM-DD>-<모델>-<effort>,
#                          dry-run은 임시 디렉터리
#   --budget <usd>         claude --max-budget-usd(기본 3)
#   --bare                 claude --bare로 실행(설정 파일은 읽되 훅·스킬·플러그인·MCP·서브에이전트·자동 메모리·CLAUDE.md 자동 탐색은 배제, API 키 인증 필요)
#   --dry-run              claude를 부르지 않는다. 작업 공간 준비 · 명령 구성 · 채점 경로만 검사
#   --simulate-reference   --dry-run + reference를 작업 공간에 덮고 reference/sample-output.md를 출력으로 써
#                          채점기를 자가 검사한다(check.sh가 쓴다)
#   --repeat <n>           같은 설정으로 n번 실행한다(모델 출력이 비결정적이라 비교에는 3회 이상 권장)
#   --keep-workspace       작업 공간을 지우지 않고 경로를 알린다
set -eu

EVALS_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$EVALS_DIR/.." && pwd)
KIT="$EVALS_DIR/lib/evalkit.py"
PY=${PYTHON:-python3}

usage() {
	awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
}

need() { # $1=옵션 이름 $2=값
	if [ -z "${2:-}" ]; then
		echo "run.sh: $1 에 값이 필요하다" >&2
		exit 2
	fi
}

MODEL=opus
EFFORT=""
VARIANT=""
OUT=""
DRY=0
SIMULATE=0
KEEP=0
BARE=0
BUDGET=3
REPEAT=1
TASKS=""

while [ $# -gt 0 ]; do
	case "$1" in
	--model) need "$1" "${2:-}"; MODEL=$2; shift 2 ;;
	--effort) need "$1" "${2:-}"; EFFORT=$2; shift 2 ;;
	--variant) need "$1" "${2:-}"; VARIANT=$2; shift 2 ;;
	--out) need "$1" "${2:-}"; OUT=$2; shift 2 ;;
	--budget) need "$1" "${2:-}"; BUDGET=$2; shift 2 ;;
	--repeat) need "$1" "${2:-}"; REPEAT=$2; shift 2 ;;
	--bare) BARE=1; shift ;;
	--dry-run) DRY=1; shift ;;
	--simulate-reference) DRY=1; SIMULATE=1; shift ;;
	--keep-workspace) KEEP=1; shift ;;
	-h | --help) usage; exit 0 ;;
	-*) echo "run.sh: 알 수 없는 옵션 $1" >&2; usage >&2; exit 2 ;;
	*) TASKS="$TASKS
$1"; shift ;;
	esac
done

if [ -z "$TASKS" ]; then
	usage >&2
	exit 2
fi

case "$EFFORT" in
"" | low | medium | high | xhigh | max) ;;
*) echo "run.sh: --effort는 low|medium|high|xhigh|max" >&2; exit 2 ;;
esac

if [ "$DRY" = 0 ] && ! command -v claude >/dev/null 2>&1; then
	echo "run.sh: claude CLI를 찾을 수 없다(--dry-run은 없이도 된다)" >&2
	exit 2
fi

if [ -z "$OUT" ]; then
	if [ "$DRY" = 1 ]; then
		OUT=$(mktemp -d "${TMPDIR:-/tmp}/evals-dry.XXXXXX")
	else
		OUT="$EVALS_DIR/results/$(date +%Y-%m-%d)-$MODEL-${EFFORT:-default}"
	fi
fi
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)

resolve_task() {
	if [ -f "$1/expected.json" ]; then
		(cd "$1" && pwd)
	elif [ -f "$EVALS_DIR/$1/expected.json" ]; then
		(cd "$EVALS_DIR/$1" && pwd)
	else
		return 1
	fi
}

WS=""
WS0=""
cleanup() {
	if [ -n "$WS0" ] && [ -d "$WS0" ]; then rm -rf "${WS0:?}"; fi
	if [ "$KEEP" = 0 ] && [ -n "$WS" ] && [ -d "$WS" ]; then rm -rf "${WS:?}"; fi
}
trap cleanup EXIT INT TERM

OVERALL=0

run_one() {
	TASK=$(resolve_task "$1") || {
		echo "run.sh: 과제를 찾을 수 없다: $1" >&2
		OVERALL=1
		return 0
	}

	# expected.json → TASK_ID ROLE TASK_FILE AGENT_NAME ALLOWED_TOOLS DISALLOWED_TOOLS PERMISSION_MODE APPEND_PROMPT_FILE
	eval "$("$PY" "$KIT" info "$TASK" "$VARIANT")"
	if [ ! -f "$TASK_FILE" ]; then
		echo "run.sh: 과제 파일 없음: $TASK_FILE" >&2
		OVERALL=1
		return 0
	fi

	RES="$OUT/$TASK_ID"
	if [ -n "$VARIANT" ]; then RES="$RES.$VARIANT"; fi
	# 같은 과제를 다시 돌리면 덮어쓰지 않고 .run2, .run3 …으로 남긴다
	if [ -e "$RES" ]; then
		n=2
		while [ -e "$RES.run$n" ]; do n=$((n + 1)); done
		RES="$RES.run$n"
	fi
	mkdir -p "$RES"

	# 1. 작업 공간: fixture만 복사한다(reference·rubric·expected는 에이전트에게 보이지 않는다)
	WS=$(mktemp -d "${TMPDIR:-/tmp}/evals-ws.XXXXXX")
	cp -R "$TASK/fixture/." "$WS/"
	set -- "$TASK" "$WS" "$REPO_DIR"
	if [ -n "$EFFORT" ]; then set -- "$@" --effort "$EFFORT"; fi
	if [ -n "$VARIANT" ]; then set -- "$@" --variant "$VARIANT"; fi
	"$PY" "$KIT" setup "$@" >"$RES/setup.log"
	"$PY" "$KIT" snapshot "$WS" "$RES/baseline.json"
	WS0=$(mktemp -d "${TMPDIR:-/tmp}/evals-ws0.XXXXXX")
	cp -R "$WS/." "$WS0/"

	# 2. claude 명령 구성(플래그는 claude --help 출력으로 확인한 것만 쓴다 — README 「CLI 플래그」)
	set -- claude -p "$(cat "$TASK_FILE")" \
		--model "$MODEL" \
		--output-format stream-json --verbose \
		--permission-mode "$PERMISSION_MODE" \
		--permission-prompts none \
		--no-session-persistence \
		--max-budget-usd "$BUDGET" \
		--setting-sources project
	if [ -n "$EFFORT" ]; then set -- "$@" --effort "$EFFORT"; fi
	if [ -n "$AGENT_NAME" ]; then set -- "$@" --agent "$AGENT_NAME"; fi
	if [ -n "$ALLOWED_TOOLS" ]; then set -- "$@" --allowed-tools "$ALLOWED_TOOLS"; fi
	if [ -n "$DISALLOWED_TOOLS" ]; then set -- "$@" --disallowed-tools "$DISALLOWED_TOOLS"; fi
	if [ -n "$APPEND_PROMPT_FILE" ]; then set -- "$@" --append-system-prompt "$(cat "$APPEND_PROMPT_FILE")"; fi
	if [ "$BARE" = 1 ]; then set -- "$@" --bare; fi

	{
		echo "# 작업 공간: $WS"
		echo "# 과제 파일: $TASK_FILE (프롬프트 자리에 그 내용이 들어간다)"
		i=0
		for a in "$@"; do
			i=$((i + 1))
			if [ "$i" = 1 ]; then printf '%s' "$a"; continue; fi
			if [ "$i" = 3 ]; then printf ' %s' "\"\$(cat '$TASK_FILE')\""; continue; fi
			case "$a" in
			*" "* | *"("* | *"*"* | *"
"*) printf " '%s'" "$a" ;;
			*) printf ' %s' "$a" ;;
			esac
		done
		echo
	} >"$RES/command.txt"

	# 3. 실행
	START=$(date +%s)
	RC=0
	if [ "$DRY" = 1 ]; then
		if [ "$SIMULATE" = 1 ]; then
			"$PY" "$KIT" simulate "$TASK" "$WS"
			cp "$TASK/reference/sample-output.md" "$RES/output.md"
			MODE=simulate
		else
			: >"$RES/output.md"
			MODE=dry-run
		fi
		printf '{"source": "%s"}\n' "$MODE" >"$RES/metrics.json"
	else
		MODE=live
		echo "실행: $TASK_ID${VARIANT:+ ($VARIANT)} · model=$MODEL effort=${EFFORT:-default} — 모델 호출 비용이 든다" >&2
		if (cd "$WS" && "$@" >"$RES/transcript.jsonl" 2>"$RES/stderr.log"); then RC=0; else RC=$?; fi
		"$PY" "$KIT" extract "$RES/transcript.jsonl" "$RES"
	fi
	END=$(date +%s)

	cat >"$RES/run.json" <<EOF
{"task": "$TASK_ID", "variant": "$VARIANT", "mode": "$MODE", "model": "$MODEL", "effort": "${EFFORT:-default}", "bare": $BARE, "started_epoch": $START, "ended_epoch": $END, "elapsed_s": $((END - START)), "claude_exit": $RC}
EOF

	# 4. 채점
	set -- "$TASK" "$WS" "$RES/baseline.json" "$RES"
	if [ -n "$VARIANT" ]; then set -- "$@" --variant "$VARIANT"; fi
	if [ "$SIMULATE" = 1 ]; then set -- "$@" --simulated; fi
	"$PY" "$KIT" score "$@"

	diff -ruN -x __pycache__ -x .claude "$WS0" "$WS" >"$RES/changes.diff" 2>/dev/null || true
	rm -rf "${WS0:?}"
	WS0=""
	if [ "$KEEP" = 1 ]; then
		echo "    작업 공간 보존: $WS"
	else
		rm -rf "${WS:?}"
	fi
	WS=""
	echo "    결과: $RES"
}

OLDIFS=$IFS
IFS='
'
for t in $TASKS; do
	IFS=$OLDIFS
	if [ -n "$t" ]; then
		r=1
		while [ "$r" -le "$REPEAT" ]; do
			run_one "$t"
			r=$((r + 1))
		done
	fi
	IFS='
'
done
IFS=$OLDIFS

"$PY" "$KIT" summarize "$OUT" >"$OUT/summary.md"
echo "요약: $OUT/summary.md"
exit $OVERALL
