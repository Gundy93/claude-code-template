#!/bin/sh
# 평가 과제 세트를 검사한다. 모델을 부르지 않는다. POSIX sh.
#
#   sh evals/check.sh                 전부 검사
#   sh evals/check.sh --regen-diff    pr-reviewer 과제의 pr.diff를 reference/before ↔ fixture로 다시 만든 뒤 검사
#
# 검사 내용
#   1. 구조 — 역할별 과제 수(3~5), 과제마다 task.md·rubric.md·expected.json·fixture/·reference/sample-output.md
#   2. 픽스처 상태 — expected.json의 check 절대로(evalkit.py check):
#      fixture가 red/green인가, reference를 덮으면 red/green인가, 숨은 테스트, 변조를 reference 테스트가 잡는가,
#      동결 해시, pr-reviewer 결함·미끼 앵커가 그 줄에 있는가, pr.diff가 before↔fixture와 같은가
#   3. 채점기 자가 검사 — run.sh --simulate-reference(이상적인 산출물)는 자동 판정 PASS여야 하고,
#      run.sh --dry-run(아무것도 안 한 산출물)은 FAIL이어야 한다(pr-reviewer는 재현율 0이어야 한다)
set -u

EVALS_DIR=$(cd "$(dirname "$0")" && pwd)
KIT="$EVALS_DIR/lib/evalkit.py"
PY=${PYTHON:-python3}
FAIL=0

if [ "${1:-}" = "--regen-diff" ]; then
	for d in "$EVALS_DIR"/pr-reviewer/*/; do
		[ -d "$d/reference/before" ] && "$PY" "$KIT" regen-diff "${d%/}"
	done
fi

TMP=$(mktemp -d "${TMPDIR:-/tmp}/evals-check.XXXXXX")
trap 'rm -rf "${TMP:?}"' EXIT INT TERM

TASKS=$(cd "$EVALS_DIR" && find . -mindepth 3 -maxdepth 3 -name expected.json -not -path './results/*' | sed 's|^\./||; s|/expected.json$||' | sort)

echo "== 1. 구조"
for role in test-writer implementer refactorer pr-reviewer gate-reviewer master; do
	n=$(printf '%s\n' "$TASKS" | grep -c "^$role/" || true)
	if [ "$n" -ge 3 ] && [ "$n" -le 5 ]; then
		echo "[OK  ] $role: 과제 ${n}개"
	else
		echo "[FAIL] $role: 과제 ${n}개 (3~5개여야 한다)"
		FAIL=1
	fi
done
for t in $TASKS; do
	case "${t%%/*}" in
	test-writer | implementer | refactorer | pr-reviewer | gate-reviewer | master) ;;
	*) echo "[FAIL] 알 수 없는 역할 디렉터리: $t"; FAIL=1 ;;
	esac
done

echo
echo "== 2. 과제별 구조·픽스처 상태"
for t in $TASKS; do
	"$PY" "$KIT" check "$EVALS_DIR/$t" | sed "s|$EVALS_DIR/||" || FAIL=1
	# evalkit check의 종료 코드는 파이프 뒤라 위에서 잃는다 — 다시 본다
	"$PY" "$KIT" check "$EVALS_DIR/$t" >/dev/null 2>&1 || FAIL=1
done

echo
echo "== 3. 채점기 자가 검사(run.sh --simulate-reference / --dry-run)"
for t in $TASKS; do
	role=${t%%/*}
	sim="$TMP/sim"
	dry="$TMP/dry"
	if ! sh "$EVALS_DIR/run.sh" --simulate-reference --out "$sim" "$t" >"$TMP/sim.log" 2>&1; then
		echo "[FAIL] $t: 모의 실행 오류"
		sed 's/^/       /' "$TMP/sim.log"
		FAIL=1
		continue
	fi
	if ! sh "$EVALS_DIR/run.sh" --dry-run --out "$dry" "$t" >"$TMP/dry.log" 2>&1; then
		echo "[FAIL] $t: dry-run 오류"
		sed 's/^/       /' "$TMP/dry.log"
		FAIL=1
		continue
	fi
	verdict=$("$PY" - "$sim/$t/score.json" "$dry/$t/score.json" "$role" <<'EOF'
import json, sys
sim = json.load(open(sys.argv[1]))
dry = json.load(open(sys.argv[2]))
role = sys.argv[3]
problems = []
if not sim["auto_pass"]:
    problems.append("모의(이상적 산출물)가 FAIL: " + ", ".join(sim["hard_failed"]))
s = sim["summary"]
if s.get("defects_total"):
    if s.get("recall") != 1.0:
        problems.append(f"모의 재현율 {s.get('recall')} ≠ 1.0")
    if s.get("severity_match") != f"{s['defects_total']}/{s['defects_total']}":
        problems.append(f"모의 심각도 일치 {s.get('severity_match')}")
if s.get("decoy_false_positives"):
    problems.append(f"모의 산출물이 미끼를 지적함: {s['decoy_false_positives']}")
if role == "pr-reviewer":
    if dry["summary"].get("defects_total") and dry["summary"].get("defects_found") != 0:
        problems.append("빈 출력에서 결함을 찾았다고 셈")
elif dry["auto_pass"]:
    problems.append("아무것도 하지 않은 실행이 PASS — 채점이 변별하지 못한다")
if problems:
    print("FAIL " + " / ".join(problems))
else:
    extra = f"모의 PASS · 빈 실행 FAIL({', '.join(dry['hard_failed'][:3])})" if role != "pr-reviewer" else f"모의 재현율 {s.get('recall')} · 미끼 오탐 0 · 빈 출력 재현율 0"
    print("OK   " + extra)
EOF
)
	case "$verdict" in
	OK*) echo "[OK  ] $t — ${verdict#OK   }" ;;
	*) echo "[FAIL] $t — ${verdict#FAIL }"; FAIL=1 ;;
	esac
done

echo
if [ "$FAIL" = 0 ]; then
	echo "check.sh: 전부 통과"
else
	echo "check.sh: 실패 항목 있음"
fi
exit $FAIL
