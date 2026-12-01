#!/bin/sh
# 훅·스크립트 회귀 테스트. 임시 디렉토리에 원격(bare)·main 저장소·워크트리를 만들고 실제로 실행한다.
#   sh plugins/multisession-tdd/tests/hooks.test.sh      (필요: git, jq)
set -u
S=$(cd "$(dirname "$0")/../scripts" && pwd -P)
T=$(mktemp -d)   # 정규화하지 않는다 — macOS의 /var → /private/var 같은 심볼릭 링크 경로로 우회를 시험한다
trap 'rm -rf "$T"' EXIT
export MSTDD_HOME="$T/home"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
pass=0; fail=0
ok() { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
ng() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; sed 's/^/     /' "$T/err" 2>/dev/null | head -5; }
# expect <기대 rc> <이름> <명령…>  — stdout은 $T/out, stderr는 $T/err
expect() { want=$1; name=$2; shift 2; "$@" >"$T/out" 2>"$T/err"; rc=$?; if [ "$rc" -eq "$want" ]; then ok "$name"; else ng "$name (rc=$rc, 기대 $want)"; fi; }
has() { if grep -q -- "$2" "$T/$1"; then ok "$3"; else ng "$3 ('$2' 없음: $(head -c 200 "$T/$1"))"; fi; }
hasnt() { if grep -q -- "$2" "$T/$1"; then ng "$3 ('$2' 있음)"; else ok "$3"; fi; }
hook() { jq -n --arg c "$2" --arg f "${3:-}" '{cwd:$c, tool_input:{file_path:$f}}' | sh "$S/$1"; }
hooknb() { jq -n --arg c "$1" --arg f "$2" '{cwd:$c, tool_input:{notebook_path:$f}}' | sh "$S/guard.sh"; }
stopbg() { jq -n --arg c "$1" '{cwd:$c, stop_hook_active:false, background_tasks:[{id:"t1",type:"subagent",status:"running"}]}' | sh "$S/stop-guard.sh"; }
stop() { jq -n --arg c "$1" --argjson a "$2" '{cwd:$c, stop_hook_active:$a}' | sh "$S/stop-guard.sh"; }
in_dir() { d=$1; shift; (cd "$d" && "$@"); }
bashhook() { jq -n --arg c "$1" --arg cmd "$2" '{cwd:$c, tool_name:"Bash", tool_input:{command:$cmd}}' | sh "$S/bash-guard.sh"; }
# 패킷 뼈대의 자리표시를 채운다(마스터가 Edit로 채우는 것을 흉내)
fill() {
  awk '
    $0 == "(한 문단)" { print "이번 게이트에서 볼 것"; next }
    $0 == "- `…` → …" { print "- `npm test` → 통과"; next }
    $0 == "- (없으면 「없음」)" { print "- 없음"; next }
    /^\| --- / { print; print "| 채움 | a | 1 | b | c |"; next }
    /^- 크기: / { print "- 크기: 파일 1개(참고 10) · 최대 파일 src/app.ts 3줄(참고 200) · 제외: 없음"; next }
    /^- (대상 테스트|왜 틀렸나\(스펙 인용\)|제안 수정|영향 수용 기준|대안\(테스트를 유지할 때 구현 방식\)):$/ { print $0 " 채움"; next }
    { print }' "$1" > "$1.t" && mv "$1.t" "$1"
}
# 검토 세션(main 워크트리 R)이 판정을 쓴다 — verdict <이슈> <NN> <값> [덧붙일 줄]
verdict() {
  vp=$(in_dir "$R" sh "$S/gate.sh" verdict-template "$1" "$2") || { echo "verdict-template 실패: $1 $2" >&2; return 1; }
  awk -v v="$3" -v x="${4:-}" '
    /^VERDICT: / { print "VERDICT: " v; next }
    $0 == "(한 문단)" { print "판정 근거"; next }
    $0 == "- (없으면 「없음」)" { print "- 없음"; next }
    { print } END { if (x != "") print x }' "$vp" > "$vp.t" && mv "$vp.t" "$vp"
}
# 패킷을 만들고 채운 뒤 NN을 출력한다 — prep <워크트리> <GATE>
prep() { p=$(in_dir "$1" sh "$S/gate.sh" prepare "$2") || return 1; fill "$p"; basename "$p" | cut -d- -f1; }
# gh 스텁 — 검색 결과는 환경 변수로 준다
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'EOF'
#!/bin/sh
[ -n "${GH_LOG:-}" ] && printf '%s\n' "$*" >> "$GH_LOG"
[ -n "${GH_FAIL:-}" ] && { echo "gh: offline" >&2; exit 1; }
case "$1 $2" in
  "issue list") printf '%s\n' "${GH_ISSUES:-[]}" ;;
  "pr list") printf '%s\n' "${GH_PRS:-[]}" ;;
  "pr view") v=${GH_PR_VIEW:-}; [ -n "$v" ] || v='{}'; printf '%s\n' "$v" ;;
  *) echo "gh stub: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$T/bin/gh"; PATH="$T/bin:$PATH"; export PATH

# ── 준비: 원격, main 저장소(설정은 커밋하지 않는다 — 워크트리가 main의 사본을 읽는지 본다)
git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/repo" 2>/dev/null
R="$T/repo"
mkdir -p "$R/src" "$R/.claude" "$R/plans"
echo 'export const a = 1' > "$R/src/app.ts"
git -C "$R" add . && git -C "$R" commit -qm init && git -C "$R" push -q origin main
cat > "$R/.claude/multisession-tdd.json" <<'EOF'
{ "checks": ["true"], "testGlobs": ["**/*.test.ts", "test/fixtures/**", "**/test-setup.ts", "src/**/spec/*.ts", "**/*.ipynb"],
  "branch": "feature/{issue}-{slug}", "base": "origin/main", "worktreeRoot": "../{repo}-wt",
  "planGlob": ["plans/issue-{issue}*.md"], "copyOnWorktree": [".env.local"], "sizeHint": {"files": 10, "lines": 200} }
EOF
echo 'SECRET=x' > "$R/.env.local"
printf -- '- [ ] T01: 로그인 실패 시 오류를 보인다\n' > "$R/plans/issue-7-login.md"

echo "# 설정·글롭"
expect 0 "config check 통과" in_dir "$R" sh "$S/config.sh" check
expect 1 "설정 없는 저장소는 check 실패" in_dir "$T/origin.git" sh "$S/config.sh" check
expect 0 "pathspecs" in_dir "$R" sh "$S/config.sh" pathspecs --exclude
has out ':(exclude,glob)\*\*/\*.test.ts' "exclude pathspec 형식"
expect 0 "branch 렌더링" in_dir "$R" sh "$S/config.sh" branch 7 login
has out 'feature/7-login' "branch = feature/7-login"
(
  . "$S/lib.sh"
  for c in "src/a.test.ts|**/*.test.ts|0" "a.test.ts|**/*.test.ts|0" "test-setup.ts|**/test-setup.ts|0" \
           "test/fixtures/h.ts|test/fixtures/**|0" "lib/test/fixtures/h.ts|test/fixtures/**|1" "src/app.ts|**/*.test.ts|1" \
           "src/spec/b.ts|src/**/spec/*.ts|0" "src/x/spec/b.ts|src/**/spec/*.ts|0" "lib/spec/b.ts|src/**/spec/*.ts|1"; do
    p=${c%%|*}; r=${c#*|}; g=${r%|*}; want=${r#*|}
    match_glob "$p" "$g"; got=$?
    if [ "$got" -eq "$want" ]; then echo "ok   match_glob $p ~ $g"; else echo "FAIL match_glob $p ~ $g (got $got)"; fi
  done
) > "$T/glob"; cat "$T/glob"
pass=$((pass + $(grep -c '^ok' "$T/glob"))); fail=$((fail + $(grep -c '^FAIL' "$T/glob")))

echo "# 상태 없음 — 전부 통과"
expect 0 "guard: 상태 없음" hook guard.sh "$R" "$R/src/a.test.ts"
expect 0 "guard: git 밖" hook guard.sh / /tmp/x.txt
expect 0 "stop: 상태 없음" stop "$R" false
hasnt out block "stop: 상태 없음이면 출력 없음"
expect 0 "context: 상태 없음" hook context.sh "$R"
hasnt out 상태 "context: 상태 없음이면 출력 없음"

echo "# wt.sh"
expect 0 "wt 생성" in_dir "$R" sh "$S/wt.sh" 7 login
W="$T/repo-wt/7-login"
[ -d "$W" ] && ok "워크트리 경로 {repo}-wt" || ng "워크트리 경로"
[ "$(git -C "$W" rev-parse --abbrev-ref HEAD)" = feature/7-login ] && ok "브랜치" || ng "브랜치"
[ -f "$W/.env.local" ] && ok "copyOnWorktree" || ng "copyOnWorktree"
[ -f "$W/plans/issue-7-login.md" ] && ok "planGlob 복사" || ng "planGlob 복사"
expect 1 "없는 base 거부" in_dir "$R" sh "$S/wt.sh" 9 nope feature/none
expect 1 "이슈 문자 검사" in_dir "$R" sh "$S/wt.sh" '7;x' bad
expect 0 "워크트리에서 main 설정 읽기" in_dir "$W" sh "$S/config.sh" check

echo "# phase.sh"
expect 0 "init" in_dir "$W" sh "$S/phase.sh" init 7 --branch feature/7-login --plan plans/issue-7-login.md --review review --master 7-login
expect 0 "show" in_dir "$W" sh "$S/phase.sh" show
has out '"base": "origin/main"' "base = wt가 남긴 값"
expect 1 "init 중복 거부" in_dir "$W" sh "$S/phase.sh" init 7 --branch b --plan p --review r --master m
expect 1 "INIT→GREEN 거부" in_dir "$W" sh "$S/phase.sh" set GREEN
expect 1 "착수 전 검색(precheck) 없이 INIT→RED 거부" in_dir "$W" sh "$S/phase.sh" set RED
has err 'precheck' "거부 사유에 precheck 안내"
expect 0 "precheck 기록" in_dir "$W" env GH_ISSUES='[{"number":3,"title":"로그인 오류 표시","state":"OPEN","url":"u3"}]' GH_PRS='[{"number":5,"title":"7 로그인","state":"OPEN","headRefName":"feature/7-old","url":"u5"}]' sh "$S/precheck.sh" 7 로그인 오류
G7="$(in_dir "$R" sh "$S/config.sh" gates)/7"
grep -q '#3' "$G7/precheck.md" && grep -q '#5' "$G7/precheck.md" && ok "precheck에 비슷한 이슈·PR" || ng "precheck 내용: $(cat "$G7/precheck.md" 2>/dev/null | head -5)"
grep -q '^- 검색 시각: ' "$G7/precheck.md" && ok "precheck 시각 기록" || ng "precheck 시각"
expect 0 "INIT→RED" in_dir "$W" sh "$S/phase.sh" set RED

echo "# Stop 훅 (RED)"
expect 0 "stop 1회: 막음" stop "$W" false
has out '"decision": "block"' "stop 1회 block"
expect 0 "stop 2회: 막음" stop "$W" true
has out block "stop 2회 block"
expect 0 "stop 3회: 통과" stop "$W" true
hasnt out block "stop 3회 통과(무한 되돌림 방지)"
expect 1 "wait: 정해진 사유 밖은 거부" in_dir "$W" sh "$S/phase.sh" wait "사용자 결정 대기"
expect 0 "wait 선언(user)" in_dir "$W" sh "$S/phase.sh" wait user "결정 대기"
expect 0 "stop: wait 표식이면 통과" stop "$W" false
hasnt out block "wait 표식 통과"
expect 0 "stop: 표식은 한 번만" stop "$W" false
has out block "표식 소비 뒤 다시 막음"

echo "# guard (RED — 테스트 편집 허용)"
expect 0 "RED: 테스트 편집 허용" hook guard.sh "$W" "$W/src/a.test.ts"
mkdir -p "$W/test/fixtures"
echo 'it("T01")' > "$W/src/a.test.ts"; echo 'export {}' > "$W/test/fixtures/h.ts"
git -C "$W" add . && git -C "$W" commit -qm "test: T01"
expect 0 "RED→GATE1" in_dir "$W" sh "$S/phase.sh" set GATE1
expect 0 "stop: 게이트 대기는 통과" stop "$W" false
hasnt out block "GATE1 대기 통과"

echo "# gate.sh"
expect 0 "prepare GATE1" in_dir "$W" sh "$S/gate.sh" prepare GATE1
P=$(cat "$T/out")
[ -f "$P" ] && ok "패킷 파일 생성" || ng "패킷 파일"
head -1 "$P" | grep -q '^MSTDD GATE1 7 seq=01 master=7-login resend=0' && ok "패킷 헤더" || ng "패킷 헤더: $(head -1 "$P")"
grep -q 'src/a.test.ts' "$P" && ok "numstat 포함" || ng "numstat"
expect 0 "prepare --resend" in_dir "$W" sh "$S/gate.sh" prepare GATE1 --resend
has out '01-GATE1.md' "resend는 seq 유지"
grep -q '^- 작성 시각: [0-9]\{4\}-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]' "$P" && ok "패킷에 작성 시각(date)" || ng "패킷 작성 시각: $(sed -n 2,6p "$P")"
grep -q '#3' "$P" && ok "GATE1 패킷에 착수 전 검색 결과" || ng "GATE1 precheck 누락"
grep -q '^## 동결 범위' "$P" && ok "GATE1 패킷에 동결 범위" || ng "동결 범위 절 누락"
expect 1 "자리표시가 남은 패킷은 check 실패" in_dir "$W" sh "$S/gate.sh" check "$P"
has out '(한 문단)' "check가 남은 자리표시를 보인다"
expect 1 "판정 없이 GATE1→GREEN 거부" in_dir "$W" sh "$S/phase.sh" set GREEN
fill "$P"
expect 0 "채운 패킷은 check 통과" in_dir "$W" sh "$S/gate.sh" check "$P"
verdict 7 01 APPROVED
expect 0 "gate status" in_dir "$W" sh "$S/gate.sh" status
has out 'VERDICT: APPROVED' "status에 verdict"
expect 0 "context: 상태 요약" hook context.sh "$W"
has out '이슈 7 · phase=GATE1' "context 요약"

echo "# guard (GREEN — 동결)"
expect 0 "GATE1→GREEN" in_dir "$W" sh "$S/phase.sh" set GREEN
expect 2 "GREEN: *.test.ts 차단" hook guard.sh "$W" "$W/src/a.test.ts"
has err 'RED-REOPEN' "차단 메시지에 RED-REOPEN 안내"
expect 2 "GREEN: 상대 경로도 차단" hook guard.sh "$W" "src/a.test.ts"
expect 2 "GREEN: 루트 test-setup.ts 차단" hook guard.sh "$W" "$W/test-setup.ts"
expect 2 "GREEN: test/fixtures 차단" hook guard.sh "$W" "$W/test/fixtures/h.ts"
expect 0 "GREEN: 구현 파일 허용" hook guard.sh "$W" "$W/src/app.ts"
expect 2 "타 워크트리 편집 차단(검토 세션)" hook guard.sh "$R" "$W/src/app.ts"
expect 2 "./ 상대 경로(루트 기준 글롭)도 차단" hook guard.sh "$W" "./test/fixtures/h.ts"
expect 2 ".. 표기도 차단" hook guard.sh "$W" "$W/src/../test/fixtures/h.ts"
expect 2 "정규화된 경로로도 차단" hook guard.sh "$W" "$(cd "$W" && pwd -P)/test/fixtures/h.ts"
expect 2 "가운데 ** 0단계(src/spec) 차단" hook guard.sh "$W" "$W/src/spec/b.ts"
expect 2 "NotebookEdit(notebook_path) 차단" hooknb "$W" "$W/nb/a.ipynb"
mkdir -p "$T/notes"
expect 0 "작업 트리 밖 파일은 동결 대상 아님" hook guard.sh "$W" "$T/notes/idea.test.ts"
mkdir -p "$T/nojq"; for t in cat dirname basename git sed date mkdir; do ln -s "$(command -v $t)" "$T/nojq/$t"; done
expect 2 "jq 없으면 동결 단계에서 차단" sh -c 'cd "$1" && echo "{}" | PATH="$2" /bin/sh "$3/guard.sh"' _ "$W" "$T/nojq" "$S"
expect 0 "stop: 서브에이전트 백그라운드면 통과" stopbg "$W"
hasnt out block "서브에이전트 진행 중 통과"
expect 0 "stop: 셸 작업만 있으면 막음" sh -c 'jq -n --arg c "$1" "{cwd:\$c, stop_hook_active:false, background_tasks:[{id:\"s\",type:\"shell\",status:\"running\"}]}" | sh "$2/stop-guard.sh"' _ "$W" "$S"
has out block "셸 작업은 허용 사유 아님"
expect 2 "대소문자만 바꾼 이름도 차단" hook guard.sh "$W" "$W/src/A.TEST.TS"
mv "$R/.claude/multisession-tdd.json" "$T/cfg.bak"
expect 0 "설정이 없어도 GATE1 스냅숏으로 판정(구현 파일 허용)" hook guard.sh "$W" "$W/src/app.ts"
expect 2 "설정이 없어도 스냅숏으로 테스트 동결" hook guard.sh "$W" "$W/src/a.test.ts"
SDW=$(in_dir "$W" sh -c '. "$1/lib.sh"; state_dir "$PWD"' _ "$S"); mv "$SDW/frozen-specs" "$T/fsW"
expect 2 "설정·스냅숏 모두 없으면 판정 불가로 차단" hook guard.sh "$W" "$W/src/app.ts"
mv "$T/fsW" "$SDW/frozen-specs"
mv "$T/cfg.bak" "$R/.claude/multisession-tdd.json"

echo "# testdiff.sh"
expect 0 "UNCHANGED" in_dir "$W" sh "$S/testdiff.sh"
echo '// x' >> "$W/src/a.test.ts"
expect 1 "워킹트리 변경 → CHANGED" in_dir "$W" sh "$S/testdiff.sh"
git -C "$W" commit -qam "sneak"
expect 1 "커밋된 변경 → CHANGED" sh "$S/testdiff.sh" -C "$W"
has out '커밋된 변경' "CHANGED 사유"
git -C "$W" reset -q --hard HEAD~1
expect 0 "되돌리면 UNCHANGED" sh "$S/testdiff.sh" -C "$W"
expect 2 "없는 sha는 검사 불가(2)" sh "$S/testdiff.sh" -C "$W" deadbeef
expect 2 "HEAD~99도 검사 불가(2)" sh "$S/testdiff.sh" -C "$W" 'HEAD~99'
expect 1 "머지가 아닌 커밋으로 redsha 거부" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "merge origin/main"
echo 'export const b = 2' > "$R/src/b.ts"; git -C "$R" add src/b.ts; git -C "$R" commit -qm "base 진행"; git -C "$R" push -q origin main
git -C "$W" fetch -q origin && git -C "$W" merge -q --no-edit origin/main
expect 0 "머지 커밋으로 redsha 갱신" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "merge origin/main"
has out 'MERGE: old redSha=' "redsha 기록 형식"
expect 1 "redsha --force는 판정 없이 거부" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "rebase" --force
has err '\-\-verdict' "거부 사유에 --verdict 안내"
expect 1 "FORCE 줄이 없는 판정으로 redsha --force 거부" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "rebase" --force --verdict 01
printf 'FORCE: redsha\n' >> "$G7/01-verdict.md"
expect 0 "판정의 FORCE 줄로 redsha --force(기록 남김)" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "rebase" --force --verdict 01
expect 1 "같은 판정의 FORCE는 한 번만" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "rebase" --force --verdict 01
SQ7=$(in_dir "$W" sh "$S/phase.sh" show | jq .gateSeq)
expect 0 "패킷에 RED sha 이력" in_dir "$W" sh "$S/gate.sh" prepare GATE2
grep -q 'RED sha 이력' "$(cat "$T/out")" && grep -q 'FORCED' "$(cat "$T/out")" && ok "이력·FORCED 표기" || ng "이력 누락"
rm -f "$(cat "$T/out")"   # 시험용 패킷을 지우고 번호를 되돌린다(뒤 시험의 판정 번호가 고정이다)
SJ7="$SDW/session.json"; jq --argjson s "$SQ7" '.gateSeq=$s' "$SJ7" > "$T/sj7" && cat "$T/sj7" > "$SJ7"
expect 1 "모르는 단계 거부(--force여도)" in_dir "$W" sh "$S/phase.sh" set green --force
expect 0 "GREEN→RED_REOPEN" in_dir "$W" sh "$S/phase.sh" set RED_REOPEN
expect 1 "재개정 판정 없이 RED_REOPEN→GREEN 거부" in_dir "$W" sh "$S/phase.sh" set GREEN
NN=$(prep "$W" RED_REOPEN); verdict 7 "$NN" REJECTED
expect 1 "REJECTED 판정으로 RED_REOPEN→RED 거부(값 불일치)" in_dir "$W" sh "$S/phase.sh" set RED
expect 0 "RED_REOPEN→GREEN(기각 판정)" in_dir "$W" sh "$S/phase.sh" set GREEN

echo "# 스택 PR"
git -C "$W" push -q origin feature/7-login 2>/dev/null
expect 0 "선행 브랜치 위에 wt" in_dir "$R" sh "$S/wt.sh" 8 next feature/7-login
has out '스택 PR' "스택 안내"
W8="$T/repo-wt/8-next"
expect 0 "init(스택)" in_dir "$W8" sh "$S/phase.sh" init 8 --branch feature/8-next --plan p.md --review review --master 8-next
expect 0 "show" in_dir "$W8" sh "$S/phase.sh" show
has out 'origin/feature/7-login' "base = 선행 브랜치(원격 보정)"
expect 0 "base 전환" in_dir "$W8" sh "$S/phase.sh" base main
has out 'origin/feature/7-login → origin/main' "base 전환 기록"

echo "# 악성 설정"
cp "$R/.claude/multisession-tdd.json" "$T/cfg.good"
jq '.base="--upload-pack=touch PWNED;false #/main"' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "옵션 주입 base는 check 실패" in_dir "$R" sh "$S/config.sh" check
expect 1 "옵션 주입 base로 wt 거부" in_dir "$R" sh "$S/wt.sh" 11 evil
[ ! -e "$R/PWNED" ] && ok "주입 명령 미실행" || ng "주입 명령 실행됨"
mkdir -p "$T/outside"; echo secret > "$T/outside/id"
jq '.copyOnWorktree=["../outside/id"] | .planGlob=["/'"${T#/}"'/outside/*"]' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "저장소 밖 경로는 check 실패" in_dir "$R" sh "$S/config.sh" check
expect 0 "wt는 밖 경로를 건너뛴다" in_dir "$R" sh "$S/wt.sh" 12 safe
if [ -e "$T/repo-wt/outside/id" ]; then ng "워크트리 루트 밖으로 씀"; else ok "밖으로 쓰지 않음"; fi
[ -z "$(git -C "$T/repo-wt/12-safe" status --porcelain)" ] && ok "밖 파일을 들여오지 않음" || ng "밖 파일 유입: $(git -C "$T/repo-wt/12-safe" status --porcelain)"
jq '.worktreeRoot="../$(touch PWNED2)-wt"' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "worktreeRoot 메타문자는 check 실패" in_dir "$R" sh "$S/config.sh" check
expect 1 "worktreeRoot 메타문자로 wt 거부" in_dir "$R" sh "$S/wt.sh" 13 meta
cp "$T/cfg.good" "$R/.claude/multisession-tdd.json"
expect 0 "링크된 워크트리에서도 wt.sh 동작" in_dir "$T/repo-wt/12-safe" sh "$S/wt.sh" 14 from-linked
mkdir -p "$T/repo-wt/7/login" && git init -q "$T/repo-wt/7/login"
expect 0 "키 충돌 없음(7/login ≠ 7-login)" stop "$T/repo-wt/7/login" false
hasnt out block "다른 저장소는 막지 않음"

echo "# wt rm"
expect 1 "진행 중이면 rm 거부" in_dir "$R" sh "$S/wt.sh" rm 7-login
expect 0 "--force rm" in_dir "$R" sh "$S/wt.sh" rm 7-login --force
[ ! -d "$W" ] && ok "워크트리 제거" || ng "워크트리 제거"
git -C "$R" rev-parse -q --verify feature/7-login >/dev/null && ok "브랜치는 남김" || ng "브랜치 보존"
expect 0 "기존 브랜치에 다시 붙이기" in_dir "$R" sh "$S/wt.sh" 7 login
has out '다시 붙였다' "재부착 안내"
expect 0 "rm 뒤 낡은 상태 없음(stop)" stop "$W" false
hasnt out block "재생성 워크트리는 막지 않음"
expect 0 "rm 뒤 context 배너 없음" hook context.sh "$W"
hasnt out 상태 "배너 없음"
echo new > "$W/untracked.txt"
expect 1 "추적 안 된 파일이 있으면 rm 거부" in_dir "$R" sh "$S/wt.sh" rm 7-login
git -C "$W" checkout -q --detach
expect 0 "detached HEAD도 --force --delete-branch로 정리" in_dir "$R" sh "$S/wt.sh" rm 7-login --force --delete-branch
[ ! -d "$W" ] && ok "detached 워크트리 제거" || ng "detached 워크트리 제거"
echo "# 같은 이슈 재시작"
expect 0 "rm 뒤 재부착한 워크트리 없음 → 다시 만들기" in_dir "$R" sh "$S/wt.sh" 7 login
expect 0 "재init" in_dir "$W" sh "$S/phase.sh" init 7 --branch feature/7-login --plan p.md --review review --master 7-login
expect 0 "재시작 뒤 RED" in_dir "$W" sh "$S/phase.sh" set RED
in_dir "$W" sh "$S/phase.sh" set GATE1 >/dev/null
expect 0 "새 패킷" in_dir "$W" sh "$S/gate.sh" prepare GATE1
hasnt out '/01-GATE1.md' "이전 판정과 번호가 겹치지 않음"
echo "# 추가 경계"
git init -q --bare -b main "$T/origin2.git"; git clone -q "$T/origin2.git" "$T/repo2" 2>/dev/null
mkdir -p "$T/repo2/.claude"; cp "$T/cfg.good" "$T/repo2/.claude/multisession-tdd.json"
[ "$(in_dir "$R" sh "$S/config.sh" gates)" != "$(in_dir "$T/repo2" sh "$S/config.sh" gates)" ] && ok "저장소마다 게이트 폴더 분리" || ng "게이트 폴더 공유"
touch "$G7/09-GATE2.md"
expect 0 "폴더에 있는 번호는 건너뜀" in_dir "$W" sh "$S/gate.sh" prepare GATE1
has out '/10-GATE1.md' "seq = 폴더 최대 + 1"
fill "$(cat "$T/out")"; verdict 7 10 APPROVED 'FORCE: GREEN→GATE1'
expect 0 "GATE1→GREEN(판정)" in_dir "$W" sh "$S/phase.sh" set GREEN
echo 'x' > "$W/side.txt"; git -C "$W" add side.txt; git -C "$W" commit -qm side
git -C "$W" checkout -q -b side-branch HEAD~1; echo y > "$W/other.txt"; git -C "$W" add other.txt; git -C "$W" commit -qm other
git -C "$W" checkout -q feature/7-login; git -C "$W" merge -q --no-edit side-branch
expect 1 "base가 아닌 브랜치를 합친 머지로 redsha 거부" in_dir "$W" sh "$S/phase.sh" redsha HEAD --note "merge side"
expect 1 "GATE1 강제 재설정 — 판정 없이 거부" in_dir "$W" sh "$S/phase.sh" set GATE1 --force
expect 1 "다른 전이의 FORCE 줄로는 거부" in_dir "$W" sh "$S/phase.sh" set REVIEW --force --verdict 10
expect 0 "GATE1 강제 재설정(판정 10의 FORCE 줄)" in_dir "$W" sh "$S/phase.sh" set GATE1 --force --verdict 10
grep -q 'FORCED verdict=10' "$MSTDD_HOME"/state/*7%2Dlogin/log && ok "FORCED 로그에 판정 번호" || ng "FORCED 로그"
expect 0 "재설정 뒤 패킷" in_dir "$W" sh "$S/gate.sh" prepare GATE1
grep -q 'GATE1 재설정' "$(cat "$T/out")" && ok "GATE1 재설정이 RED sha 이력에" || ng "재설정 이력 누락"
fill "$(cat "$T/out")"; verdict 7 11 APPROVED
expect 0 "재설정 뒤 GATE1→GREEN" in_dir "$W" sh "$S/phase.sh" set GREEN
expect 0 "stop: 셸+서브에이전트 섞이면 통과(GREEN)" sh -c 'jq -n --arg c "$1" "{cwd:\$c, stop_hook_active:false, background_tasks:[{id:\"s\",type:\"shell\"},{id:\"a\",type:\"subagent\"}]}" | sh "$2/stop-guard.sh"' _ "$W" "$S"
hasnt out block "섞인 경우 허용"
[ "$(env -u MSTDD_HOME XDG_STATE_HOME=rel sh "$S/config.sh" root)" = "$HOME/.local/state/multisession-tdd" ] && ok "상대 XDG_STATE_HOME 무시" || ng "상대 XDG 처리"
[ "$(env -u MSTDD_HOME XDG_STATE_HOME=/x/y sh "$S/config.sh" root)" = "/x/y/multisession-tdd" ] && ok "절대 XDG_STATE_HOME 사용" || ng "절대 XDG 처리"
mkdir -p "$T/repo-wt/12-safe/sub/dir"
expect 0 "링크된 워크트리 하위 폴더에서 wt.sh" in_dir "$T/repo-wt/12-safe/sub/dir" sh "$S/wt.sh" 15 from-sub
if command -v dash >/dev/null 2>&1; then
  expect 1 "dash: 인수 없는 config.sh는 사용법(1)" in_dir "$R" dash "$S/config.sh"
fi

# ───────────────── v1.1.0 — 안전 장치 · 결과 검사 · 판정 검증 ─────────────────
# pass <워크트리> <이슈> <GATE> <판정값> — 패킷을 채우고 검토 세션 판정을 쓴다
pass_gate() { _nn=$(prep "$1" "$3") && verdict "$2" "$_nn" "$4"; }
echo "# 이슈 20 준비"
expect 0 "wt 20" in_dir "$R" sh "$S/wt.sh" 20 guard
W20="$T/repo-wt/20-guard"
G20="$(in_dir "$R" sh "$S/config.sh" gates)/20"
in_dir "$W20" sh "$S/phase.sh" init 20 --branch feature/20-guard --plan p.md --review review --master 20-guard >/dev/null
in_dir "$W20" sh "$S/precheck.sh" 20 guard >/dev/null
in_dir "$W20" sh "$S/phase.sh" set RED >/dev/null
echo 'it("T20")' > "$W20/src/g.test.ts"; echo 'export const g = 0' > "$W20/src/g.ts"
git -C "$W20" add . && git -C "$W20" commit -qm "test: T20"
in_dir "$W20" sh "$S/phase.sh" set GATE1 >/dev/null
echo '// gate 대기 중 수정' >> "$W20/src/g.test.ts"
pass_gate "$W20" 20 GATE1 APPROVED
expect 1 "GATE1 대기 중 고친 테스트 — GATE1→GREEN 거부" in_dir "$W20" sh "$S/phase.sh" set GREEN
git -C "$W20" checkout -q -- src/g.test.ts
expect 0 "20: GATE1→GREEN" in_dir "$W20" sh "$S/phase.sh" set GREEN

echo "# Bash 훅 — git"
expect 2 "--no-verify 거부" bashhook "$W20" 'git commit --no-verify -m "x"'
has err 'no-verify' "거부 사유"
expect 2 "commit -n(묶은 단축 옵션) 거부" bashhook "$W20" 'git commit -anm wip'
expect 0 "메시지 안의 -n은 통과" bashhook "$W20" 'git commit -m "add -n flag docs"'
expect 2 "push --force 거부" bashhook "$W20" 'git push --force origin feature/20-guard'
expect 2 "push -f 거부" bashhook "$W20" 'git push -f'
expect 2 "+refspec 거부" bashhook "$W20" 'git push origin +feature/20-guard'
expect 0 "--force-with-lease 허용" bashhook "$W20" 'git push --force-with-lease origin feature/20-guard'
expect 2 "기본 브랜치로 push 거부" bashhook "$W20" 'git push origin main'
expect 2 "refs/heads/main push 거부" bashhook "$W20" 'git push origin HEAD:refs/heads/main'
expect 2 "-C 옵션 뒤 push도 판정" bashhook "$W20" "git -C $W20 push origin HEAD:main"
expect 2 "&& 뒤 push도 판정" bashhook "$W20" 'git status && git push origin main'
expect 2 "--all push 거부" bashhook "$W20" 'git push --all origin'
expect 0 "작업 브랜치 push 허용" bashhook "$W20" 'git push -u origin feature/20-guard'
expect 2 "기본 브랜치에서 refspec 없는 push 거부" bashhook "$R" 'git push'
expect 0 "PR 생성은 막지 않음" bashhook "$W20" 'gh pr create --base main --title t --body-file b.md'
expect 0 "PR 머지는 막지 않음" bashhook "$W20" 'gh pr merge 5 --merge'
expect 0 "설정 없는 저장소는 git 규칙 없음" bashhook "$T/repo-wt/7/login" 'git push --force'

echo "# Bash 훅 — 동결·상태·판정"
expect 2 "동결: sed -i 테스트 거부" bashhook "$W20" "sed -i '' 's/a/b/' src/g.test.ts"
expect 2 "동결: 리다이렉트 거부" bashhook "$W20" 'echo x >> src/g.test.ts'
expect 2 "동결: 붙은 리다이렉트 거부" bashhook "$W20" 'echo x>src/g.test.ts'
expect 2 "동결: tee 거부" bashhook "$W20" 'printf x | tee -a src/g.test.ts'
expect 2 "동결: git checkout -- 거부" bashhook "$W20" 'git checkout HEAD~1 -- src/g.test.ts'
expect 2 "동결: git restore 거부" bashhook "$W20" 'git restore --source=HEAD~1 src/g.test.ts'
expect 2 "동결: perl -pi 거부" bashhook "$W20" "perl -pi -e 's/a/b/' src/g.test.ts"
expect 0 "동결: 구현 파일 리다이렉트 허용" bashhook "$W20" 'echo x >> src/g.ts'
expect 0 "동결: 테스트 읽기는 허용" bashhook "$W20" 'cat src/g.test.ts && grep -n T20 src/g.test.ts > /dev/null'
expect 2 "상태 파일 직접 쓰기 거부" bashhook "$W20" "echo DONE > $MSTDD_HOME/state/x/phase"
expect 2 "phase.sh --force(판정 없음) 거부" bashhook "$W20" "sh $S/phase.sh set REVIEW --force"
expect 0 "phase.sh --force --verdict는 통과(검사는 phase.sh가)" bashhook "$W20" "sh $S/phase.sh set REVIEW --force --verdict 03"
expect 2 "마스터 세션의 판정 파일 쓰기 거부" bashhook "$W20" "printf 'VERDICT: APPROVED' > $G20/01-verdict.md"
expect 0 "따옴표 없는 heredoc 백틱 — 경고만" bashhook "$W20" "$(printf 'cat <<EOF > notes.md\nrun `date`\nEOF')"
has out 'additionalContext' "백틱 경고 출력"
expect 0 "따옴표 heredoc은 경고 없음" bashhook "$W20" "$(printf "cat <<'EOF' > notes.md\nrun \`date\`\nEOF")"
hasnt out 'additionalContext' "따옴표 heredoc 경고 없음"
mkdir -p "$T/plain"; git -C "$T/plain" init -q
expect 0 "설정 없는 저장소는 heredoc 백틱도 경고 없음(다른 프로젝트에 영향 없음)" bashhook "$T/plain" "$(printf 'cat <<EOF > notes.md\nrun `date`\nEOF')"
hasnt out 'additionalContext' "다른 프로젝트 경고 없음"
expect 0 "설정 없는 저장소의 force push는 막지 않는다" bashhook "$T/plain" 'git push --force origin main'
expect 0 "설정 없는 저장소의 다른 phase.sh --force는 막지 않는다" bashhook "$T/plain" './phase.sh deploy --force'
expect 0 "heredoc 본문의 --no-verify 문자열은 통과" bashhook "$W20" "$(printf "git commit -F - <<'EOF'\nnote: never use --no-verify\nEOF")"
expect 0 "상태 없는 디렉토리 — 통과" bashhook "$T/notes" 'echo x > a.test.ts'

echo "# guard — 상태·판정 파일"
expect 2 "Edit: 상태 파일 거부" hook guard.sh "$W20" "$MSTDD_HOME/state/x/phase"
expect 2 "Edit: 마스터의 판정 파일 거부" hook guard.sh "$W20" "$G20/01-verdict.md"
expect 0 "Edit: 검토 세션의 판정 파일 허용" hook guard.sh "$R" "$G20/09-verdict.md"
expect 0 "Edit: 마스터의 패킷 허용" hook guard.sh "$W20" "$G20/01-GATE1.md"

echo "# 결과 검사 — 고친 방법과 무관하게 전이에서 잡는다"
python3 -c "open('$W20/src/g.test.ts','a').write('// py\n')" 2>/dev/null || echo '// py' >> "$W20/src/g.test.ts"
expect 1 "다른 도구로 고친 테스트 — GREEN→GATE2 거부" in_dir "$W20" sh "$S/phase.sh" set GATE2
has err '동결' "거부 사유에 동결"
git -C "$W20" commit -qam "sneak"
expect 1 "커밋해도 거부" in_dir "$W20" sh "$S/phase.sh" set GATE2
git -C "$W20" reset -q --hard HEAD~1
echo 'it("new")' > "$W20/src/new.test.ts"
expect 1 "추적 안 된 새 테스트 — 거부" in_dir "$W20" sh "$S/phase.sh" set GATE2
rm "$W20/src/new.test.ts"
mv "$R/.claude/multisession-tdd.json" "$T/cfg.bak"
expect 1 "검사 불가(설정 없음)도 거부" in_dir "$W20" sh "$S/phase.sh" set GATE2
mv "$T/cfg.bak" "$R/.claude/multisession-tdd.json"
NN20=$(ls "$G20" | sed -n 's/^\([0-9]*\)-verdict.md$/\1/p' | tail -n 1)
printf 'FORCE: GREEN→REVIEW\n' >> "$G20/$NN20-verdict.md"
echo '// y' >> "$W20/src/g.test.ts"
expect 1 "--force 전이도 결과 검사" in_dir "$W20" sh "$S/phase.sh" set REVIEW --force --verdict "$NN20"
git -C "$W20" checkout -q -- src/g.test.ts
expect 0 "되돌리면 GREEN→GATE2" in_dir "$W20" sh "$S/phase.sh" set GATE2

echo "# 판정 형식 (C10)"
NN=$(prep "$W20" GATE2)
grep -q 'TEST PATHS UNCHANGED' "$G20/$NN-GATE2.md" && ok "GATE2 패킷에 동결 검사 결과" || ng "동결 검사 결과 누락"
verdict 20 "$NN" APPROVED_WITH_CONDITIONS
expect 1 "형식 밖 값은 verdict-check 실패" in_dir "$W20" sh "$S/gate.sh" verdict-check "$G20/$NN-verdict.md"
expect 1 "형식 밖 값으로 전이 거부" in_dir "$W20" sh "$S/phase.sh" set REFACTOR
rm "$G20/$NN-verdict.md"; verdict 20 "$NN" "APPROVED — 조건부"
expect 1 "값 뒤에 설명이 붙으면 실패" in_dir "$W20" sh "$S/gate.sh" verdict-check "$G20/$NN-verdict.md"
rm "$G20/$NN-verdict.md"
expect 1 "패킷이 없는 번호는 verdict-template 거부" in_dir "$R" sh "$S/gate.sh" verdict-template 20 99
in_dir "$R" sh "$S/gate.sh" verdict-template 20 "$NN" > "$T/vp"
expect 1 "값을 고르지 않은 뼈대는 실패" in_dir "$W20" sh "$S/gate.sh" verdict-check "$(cat "$T/vp")"
rm "$(cat "$T/vp")"; verdict 20 "$NN" APPROVED
expect 0 "정해진 값은 통과" in_dir "$W20" sh "$S/gate.sh" verdict-check "$G20/$NN-verdict.md"
has out '^APPROVED$' "verdict-check는 값을 출력"
grep -q '^- 작성 시각: ' "$G20/$NN-verdict.md" && ok "판정 뼈대에 작성 시각" || ng "판정 작성 시각"
cp "$G20/$NN-GATE2.md" "$T/pk.orig"; echo '덧붙임' >> "$G20/$NN-GATE2.md"
expect 1 "판정 뒤 패킷이 바뀌면 전이 거부" in_dir "$W20" sh "$S/phase.sh" set REFACTOR
has err '패킷' "거부 사유에 패킷"
cp "$T/pk.orig" "$G20/$NN-GATE2.md"
expect 1 "다른 게이트의 값 대응 — GATE2 APPROVED로 GATE2→GREEN 거부" in_dir "$W20" sh "$S/phase.sh" set GREEN
expect 0 "GATE2→REFACTOR" in_dir "$W20" sh "$S/phase.sh" set REFACTOR
expect 0 "REFACTOR→REVIEW" in_dir "$W20" sh "$S/phase.sh" set REVIEW

echo "# 전이 표 (D11)"
expect 0 "REVIEW→GATE3" in_dir "$W20" sh "$S/phase.sh" set GATE3
pass_gate "$W20" 20 GATE3 CHANGES_REQUESTED
expect 1 "GATE3→RED는 열지 않는다" in_dir "$W20" sh "$S/phase.sh" set RED
expect 0 "GATE3→RED_REOPEN(변경 요청 판정)" in_dir "$W20" sh "$S/phase.sh" set RED_REOPEN
pass_gate "$W20" 20 RED_REOPEN RED_REOPEN_APPROVED
expect 0 "RED_REOPEN→RED(재개정 승인)" in_dir "$W20" sh "$S/phase.sh" set RED
echo 'it("T20b")' >> "$W20/src/g.test.ts"; git -C "$W20" commit -qam "test: T20 수정"
in_dir "$W20" sh "$S/phase.sh" set GATE1 >/dev/null; pass_gate "$W20" 20 GATE1 APPROVED
expect 0 "재개정 뒤 GATE1→GREEN(새 기준점)" in_dir "$W20" sh "$S/phase.sh" set GREEN
expect 1 "GREEN→REVIEW 건너뛰기는 열지 않는다" in_dir "$W20" sh "$S/phase.sh" set REVIEW
in_dir "$W20" sh "$S/phase.sh" set GATE2 >/dev/null; pass_gate "$W20" 20 GATE2 APPROVED
in_dir "$W20" sh "$S/phase.sh" set REFACTOR >/dev/null; in_dir "$W20" sh "$S/phase.sh" set REVIEW >/dev/null
in_dir "$W20" sh "$S/phase.sh" set GATE3 >/dev/null; pass_gate "$W20" 20 GATE3 APPROVED
expect 0 "GATE3→PR" in_dir "$W20" sh "$S/phase.sh" set PR
expect 0 "PR→DONE" in_dir "$W20" sh "$S/phase.sh" set DONE
has out '메모리 정리' "DONE 전이가 메모리 정리 단계를 알린다"
SD20=$(in_dir "$W20" sh -c '. "$1/lib.sh"; state_dir "$PWD"' _ "$S")
[ -f "$SD20/sweep-pending" ] && ok "DONE에서 메모리 정리 대기 표식" || ng "sweep-pending 없음"
expect 0 "context: 정리 대기를 세션 시작 때 알린다" hook context.sh "$W20"
has out '메모리 정리' "SessionStart 배너에 정리 대기"
expect 0 "stop: DONE이어도 메모리 정리 전이면 막음" stop "$W20" false
has out 'swept' "막는 사유에 phase.sh swept 안내"
expect 0 "정리 대기 중에는 DONE에서도 대기 선언을 받는다(사용자 선택 기다리기)" in_dir "$W20" sh "$S/phase.sh" wait user "교훈 행선지 선택"
has out '대기 선언' "DONE 정리 대기 중 wait 접수"
expect 0 "stop: 대기 선언이 있으면 정리 대기여도 통과" stop "$W20" false
hasnt out block "대기 선언으로 멈춤"
expect 0 "stop: 정리 대기 1회" stop "$W20" false
has out block "정리 대기 막음 1"
expect 0 "stop: 정리 대기 2회" stop "$W20" true
has out block "정리 대기 막음 2"
expect 0 "stop: 같은 멈춤 3회째는 통과(무한 되돌림 없음)" stop "$W20" true
hasnt out block "정리 대기도 2회 상한"
expect 0 "DONE→RED_REOPEN 직접 전이" in_dir "$W20" sh "$S/phase.sh" set RED_REOPEN
[ ! -f "$SD20/sweep-pending" ] && ok "DONE에서 작업으로 돌아가면 정리 대기 해제(다음 DONE에서 다시)" || ng "sweep-pending 남음"
pass_gate "$W20" 20 RED_REOPEN REJECTED
expect 0 "기각 뒤 RED_REOPEN→REVIEW" in_dir "$W20" sh "$S/phase.sh" set REVIEW

echo "# 대기 선언 (D12)"
expect 0 "wait review" in_dir "$W20" sh "$S/phase.sh" wait review "GATE-3 회신"
expect 0 "wait ci" in_dir "$W20" sh "$S/phase.sh" wait ci "검사 실행 중"
grep -q 'wait: ci 검사 실행 중' "$MSTDD_HOME"/state/*20%2Dguard/log && ok "사유 값이 로그에" || ng "wait 로그"
expect 0 "stop: wait 표식이면 통과" stop "$W20" false
hasnt out block "wait 통과"
expect 0 "stop 막음 안내에 정해진 사유" stop "$W20" false
has out 'review' "막음 안내에 사유 값"
in_dir "$W20" sh "$S/phase.sh" set GATE3 >/dev/null
expect 0 "게이트 단계의 wait는 불필요(표식 없음)" in_dir "$W20" sh "$S/phase.sh" wait review "회신"
has out '불필요' "불필요 안내"
ls "$MSTDD_HOME"/state/*20%2Dguard/waiting >/dev/null 2>&1 && ng "게이트 단계에 표식이 생김" || ok "게이트 단계는 표식 없음"

echo "# 패킷 자리표시 (C7)"
P20=$(in_dir "$W20" sh "$S/gate.sh" prepare GATE3)
expect 1 "GATE3 뼈대는 check 실패" in_dir "$W20" sh "$S/gate.sh" check "$P20"
has out '크기' "크기 자리표시를 잡는다"
has out '표' "빈 표를 잡는다"
fill "$P20"
expect 0 "채운 GATE3 패킷은 통과" in_dir "$W20" sh "$S/gate.sh" check "$P20"
grep -q '^- base 대조: 최신' "$P20" && ok "패킷에 base 원격 대조 결과" || ng "base 대조 누락: $(grep base "$P20" | head -3)"

echo "# 시각 문장 삭제 (C6)"
if grep -n '시각은 `date`' "$S/../skills"/*/SKILL.md >/dev/null; then ng "스킬에 「시각은 date로」 문장이 남음"; else ok "스킬의 시각 문장 삭제"; fi

echo "# fresh-ref (C8)"
expect 0 "최신 ref" in_dir "$W20" sh "$S/fresh-ref.sh" origin/main
has out '^FRESH origin/main' "FRESH 출력"
git clone -q "$T/origin.git" "$T/other" 2>/dev/null
echo c > "$T/other/c.txt"; git -C "$T/other" add c.txt; git -C "$T/other" commit -qm c; git -C "$T/other" push -q origin main
expect 1 "--no-fetch면 낡은 ref 보고" in_dir "$W20" sh "$S/fresh-ref.sh" --no-fetch origin/main
has out '^STALE origin/main' "STALE 출력"
expect 0 "fetch 뒤 최신" in_dir "$W20" sh "$S/fresh-ref.sh" origin/main
[ "$(git -C "$W20" rev-parse origin/main)" = "$(git -C "$T/other" rev-parse HEAD)" ] && ok "fetch로 ref 갱신" || ng "ref 미갱신"
expect 2 "없는 원격은 확인 불가(2)" in_dir "$W20" sh "$S/fresh-ref.sh" nope/main
git -C "$W20" push -q origin feature/20-guard
H=$(git -C "$W20" rev-parse HEAD)
expect 0 "PR head 대조 일치" in_dir "$W20" env GH_PR_VIEW='{"headRefName":"feature/20-guard","headRefOid":"'"$H"'"}' sh "$S/fresh-ref.sh" --pr 5
expect 1 "PR head가 원격 ref와 다르면 실패" in_dir "$W20" env GH_PR_VIEW='{"headRefName":"feature/20-guard","headRefOid":"0000000000000000000000000000000000000000"}' sh "$S/fresh-ref.sh" --pr 5

echo "# precheck (C9)"
expect 1 "gh 실패는 기록 없이 실패" in_dir "$W20" env GH_FAIL=1 sh "$S/precheck.sh" 30 x
G30="$(in_dir "$R" sh "$S/config.sh" gates)/30"
[ ! -f "$G30/precheck.md" ] && ok "실패하면 파일 없음" || ng "실패인데 파일 생김"
expect 0 "--unavailable 명시 기록" in_dir "$W20" sh "$S/precheck.sh" 30 --unavailable "오프라인"
grep -q '검색 불가: 오프라인' "$G30/precheck.md" && ok "검색 불가 사유 기록" || ng "검색 불가 기록"
expect 0 "검색어 없이 다시 — 저장된 검색어로" in_dir "$W20" env GH_LOG="$T/ghlog" sh "$S/precheck.sh" 20
grep -q 'guard' "$T/ghlog" && ok "저장된 검색어 재사용" || ng "검색어 재사용: $(cat "$T/ghlog" 2>/dev/null)"

echo "# 동결 목록 (B3)"
expect 0 "wt 21" in_dir "$R" sh "$S/wt.sh" 21 fixture
W21="$T/repo-wt/21-fixture"
in_dir "$W21" sh "$S/phase.sh" init 21 --branch feature/21-fixture --plan p.md --review review --master 21-fixture >/dev/null
in_dir "$W21" sh "$S/precheck.sh" 21 fixture >/dev/null
in_dir "$W21" sh "$S/phase.sh" set RED >/dev/null
printf '../x\n' > "$T/flbad"
expect 1 "목록: 저장소 밖 경로 거부" in_dir "$W21" sh "$S/phase.sh" freeze set "$T/flbad"
printf 'src/f.test.ts\n\n' > "$T/fl"
expect 0 "목록 설정(RED)" in_dir "$W21" sh "$S/phase.sh" freeze set "$T/fl"
expect 0 "RED에서는 테스트 리다이렉트 허용" bashhook "$W21" 'echo x >> src/zz.test.ts'
mkdir -p "$W21/test/fixtures"; echo 'it("F")' > "$W21/src/f.test.ts"; echo 'export const d = 1' > "$W21/test/fixtures/data.ts"
git -C "$W21" add . && git -C "$W21" commit -qm "test: F"
in_dir "$W21" sh "$S/phase.sh" set GATE1 >/dev/null
P21=$(in_dir "$W21" sh "$S/gate.sh" prepare GATE1)
sed -n '/^## 동결 범위/,/^## /p' "$P21" | grep -q 'src/f.test.ts' && ok "GATE1 패킷에 동결 목록" || ng "동결 목록 누락"
expect 1 "GATE1 이후 목록 변경 거부" in_dir "$W21" sh "$S/phase.sh" freeze clear
fill "$P21"; verdict 21 "$(basename "$P21" | cut -d- -f1)" APPROVED
expect 0 "21: GATE1→GREEN" in_dir "$W21" sh "$S/phase.sh" set GREEN
expect 0 "목록 밖 테스트 장치는 편집 허용" hook guard.sh "$W21" "$W21/test/fixtures/data.ts"
expect 2 "목록 안은 차단" hook guard.sh "$W21" "$W21/src/f.test.ts"
expect 2 "목록 안은 Bash로도 차단" bashhook "$W21" 'echo x >> src/f.test.ts'
echo 'export const d = 2' > "$W21/test/fixtures/data.ts"; git -C "$W21" commit -qam "구현: 픽스처"
expect 0 "testdiff는 목록 기준(목록 밖 변경은 무변경)" in_dir "$W21" sh "$S/testdiff.sh"
expect 0 "목록 밖 변경은 전이 허용" in_dir "$W21" sh "$S/phase.sh" set GATE2
expect 0 "freeze show" in_dir "$W21" sh "$S/phase.sh" freeze show
has out 'src/f.test.ts' "show 출력"

echo "# 재개정 기각 뒤 복귀 — 출발 단계로만"
pass_gate "$W21" 21 GATE2 CHANGES_REQUESTED
expect 0 "21: GATE2→RED_REOPEN" in_dir "$W21" sh "$S/phase.sh" set RED_REOPEN
pass_gate "$W21" 21 RED_REOPEN REJECTED
expect 1 "GATE2에서 온 기각은 REVIEW로 건너뛰지 못한다" in_dir "$W21" sh "$S/phase.sh" set REVIEW
has err 'GREEN' "거부 사유에 돌아갈 단계"
expect 1 "REFACTOR로도 건너뛰지 못한다" in_dir "$W21" sh "$S/phase.sh" set REFACTOR
expect 0 "GATE2에서 온 기각은 GREEN으로" in_dir "$W21" sh "$S/phase.sh" set GREEN

echo "# pr-watch (B4)"
cat > "$T/bin/launch" <<'EOF'
#!/bin/sh
printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$LAUNCH_LOG"
EOF
chmod +x "$T/bin/launch"; LAUNCH_LOG="$T/launch.log"; export LAUNCH_LOG
jq '.prWatch={sessions:[{name:"{issue}-check",prompt:"/check {pr}"},{name:"{issue}-review",prompt:"/review {pr}"}]}' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 0 "PR 감지 → 세션 둘" in_dir "$W20" env GH_PRS='[{"number":41,"headRefName":"feature/20-guard"},{"number":42,"headRefName":"feature/21-fixture"}]' sh "$S/pr-watch.sh" 20 --minutes 1 --interval 1 --launcher "$T/bin/launch"
[ "$(wc -l < "$T/launch.log" | tr -d ' ')" = 2 ] && ok "세션 둘을 띄움" || ng "띄운 수: $(cat "$T/launch.log")"
grep -q '|20-check|/check 41$' "$T/launch.log" && ok "이름·프롬프트 치환" || ng "치환: $(cat "$T/launch.log")"
head -1 "$T/launch.log" | grep -q "^$(cd "$R" && pwd -P)|" && ok "검사 세션은 main 워크트리에서" || ng "cwd: $(head -1 "$T/launch.log")"
expect 1 "PR이 없으면 시간 초과" in_dir "$W20" env GH_PRS='[]' sh "$S/pr-watch.sh" 20 --minutes 0 --interval 1 --launcher "$T/bin/launch"
rm -f "$T/launch.log"
jq '.prWatch={sessions:[{name:"{issue}-pr{pr}",prompt:"/check {pr}"}]}' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 0 "config check: 이름의 {pr} 자리 허용" in_dir "$R" sh "$S/config.sh" check
expect 0 "이름에 {pr}이 있어도 띄운다" in_dir "$W20" env GH_PRS='[{"number":41,"headRefName":"feature/20-guard"}]' sh "$S/pr-watch.sh" 20 --minutes 1 --interval 1 --launcher "$T/bin/launch"
grep -q '|20-pr41|/check 41$' "$T/launch.log" && ok "이름의 {pr} 치환" || ng "이름 치환: $(cat "$T/launch.log" 2>/dev/null)"
rm -f "$T/launch.log"
jq '.prWatch={sessions:[{name:"{issue}-x",prompt:"/check {pr}; touch PWNED3"}]}' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "프롬프트의 셸 메타문자 거부" in_dir "$W20" env GH_PRS='[{"number":41,"headRefName":"feature/20-guard"}]' sh "$S/pr-watch.sh" 20 --minutes 1 --interval 1 --launcher "$T/bin/launch"
[ ! -f "$T/launch.log" ] && ok "거부하면 아무것도 띄우지 않음" || ng "주입 설정으로 띄움"
expect 1 "config check도 prWatch 메타문자 거부" in_dir "$R" sh "$S/config.sh" check
jq '.prReview={authors:["a b"]}' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "config check: prReview.authors 형식" in_dir "$R" sh "$S/config.sh" check
jq '.prWatch={sessions:[]}' "$T/cfg.good" > "$R/.claude/multisession-tdd.json"
expect 1 "세션 목록이 비면 실패" in_dir "$W20" sh "$S/pr-watch.sh" 20 --minutes 0 --launcher "$T/bin/launch"
cp "$T/cfg.good" "$R/.claude/multisession-tdd.json"

echo "# away.sh (B5)"
expect 1 "부재 아님 — active 1" in_dir "$R" sh "$S/away.sh" active
expect 0 "away on" in_dir "$R" sh "$S/away.sh" on "회의"
AF=$(cat "$T/out")
[ -f "$AF" ] && grep -q '회의' "$AF" && ok "부재 파일·메모" || ng "부재 파일"
expect 1 "중복 on 거부" in_dir "$R" sh "$S/away.sh" on
expect 0 "active 0" in_dir "$R" sh "$S/away.sh" active
expect 0 "보류 항목 추가" in_dir "$R" sh "$S/away.sh" add "이슈 20 발행 승인"
grep -q '이슈 20 발행 승인' "$AF" && ok "보류 목록에 기록" || ng "보류 기록"
expect 0 "status" in_dir "$W20" sh "$S/away.sh" status
has out '^away ' "워크트리에서도 같은 저장소 부재 상태"
expect 0 "away off" in_dir "$R" sh "$S/away.sh" off
grep -q '^- 종료: ' "$AF" && ok "종료 시각 기록" || ng "종료 기록"
expect 1 "off 뒤 active 1" in_dir "$R" sh "$S/away.sh" active

echo "# 코드 리뷰 재현 — 이슈 22"
expect 0 "wt 22" in_dir "$R" sh "$S/wt.sh" 22 harden
W22="$T/repo-wt/22-harden"; G22="$(in_dir "$R" sh "$S/config.sh" gates)/22"; SD22=$(in_dir "$W22" sh -c '. "$1/lib.sh"; state_dir "$PWD"' _ "$S")
in_dir "$W22" sh "$S/phase.sh" init 22 --branch feature/22-harden --plan p.md --review review --master 22-harden >/dev/null
in_dir "$W22" sh "$S/precheck.sh" 22 harden >/dev/null
in_dir "$W22" sh "$S/phase.sh" set RED >/dev/null
mkdir -p "$W22/test/fixtures"; echo 'it("H")' > "$W22/src/h.test.ts"; echo 'export const f = 1' > "$W22/test/fixtures/f.ts"
git -C "$W22" add . && git -C "$W22" commit -qm "test: H"
in_dir "$W22" sh "$S/phase.sh" set GATE1 >/dev/null; pass_gate "$W22" 22 GATE1 APPROVED
expect 0 "22: GATE1→GREEN" in_dir "$W22" sh "$S/phase.sh" set GREEN
expect 0 "세션 기록(SessionStart)" sh -c 'jq -n --arg c "$1" "{cwd:\$c, session_id:\"sid-master-22\"}" | sh "$2/context.sh"' _ "$W22" "$S"

echo "## 차단-2 꾸민 머지로 기준점 옮기기"
python3 -c "open('$W22/src/h.test.ts','w').write('// gutted\n')" 2>/dev/null || echo '// gutted' > "$W22/src/h.test.ts"
git -C "$W22" commit -qam "wip"
git -C "$W22" fetch -q origin
M=$(git -C "$W22" commit-tree "HEAD^{tree}" -p HEAD -p origin/main -m "Merge origin/main")
git -C "$W22" reset -q --hard "$M"
expect 1 "테스트를 바꾼 머지로 redsha 거부" in_dir "$W22" sh "$S/phase.sh" redsha HEAD --note "merge origin/main"
git -C "$W22" reset -q --hard HEAD~1; git -C "$W22" reset -q --hard HEAD~1
echo 'it("base")' > "$T/other/base.test.ts"; git -C "$T/other" add base.test.ts; git -C "$T/other" commit -qm "base 테스트"; git -C "$T/other" pull -q --no-rebase --no-edit origin main 2>/dev/null; git -C "$T/other" push -q origin HEAD:main
git -C "$W22" fetch -q origin; git -C "$W22" merge -q --no-edit origin/main
expect 0 "base가 바꾼 테스트만 들어온 머지는 redsha 허용" in_dir "$W22" sh "$S/phase.sh" redsha HEAD --note "merge origin/main"

echo "## 차단-3 설정으로 동결 범위 지우기"
expect 2 "Edit: 마스터가 설정 파일 쓰기 거부" hook guard.sh "$W22" "$R/.claude/multisession-tdd.json"
expect 2 "Bash: 마스터가 설정 파일 쓰기 거부" bashhook "$W22" "jq '.testGlobs=[\"x/**\"]' $R/.claude/multisession-tdd.json > $R/.claude/multisession-tdd.json"
cp "$R/.claude/multisession-tdd.json" "$T/cfg22"; jq '.testGlobs=["nothing/**"]' "$T/cfg22" > "$R/.claude/multisession-tdd.json"
echo '// weaken' >> "$W22/src/h.test.ts"
expect 1 "설정을 바꿔도 GATE1 스냅숏으로 동결 검사" in_dir "$W22" sh "$S/testdiff.sh"
expect 2 "설정을 바꿔도 Edit 동결 유지" hook guard.sh "$W22" "$W22/src/h.test.ts"
cp "$T/cfg22" "$R/.claude/multisession-tdd.json"; git -C "$W22" checkout -q -- src/h.test.ts

echo "## 차단-4 cd·세션·상태 위조"
expect 2 "cd 뒤 상대 경로로 상태 파일 쓰기 거부" bashhook "$W22" "cd '$SD22' && echo DONE > phase"
expect 2 "cd 뒤 상대 경로로 판정 고치기 거부" bashhook "$W22" "cd '$G22' && sed -i '' 's/a/b/' 01-verdict.md"
expect 2 "판정할 수 없는 cd 뒤 상대 쓰기 거부" bashhook "$W22" 'cd "$X" && echo y > 02-verdict.md'
expect 0 "cd 뒤 구현 파일 쓰기는 허용" bashhook "$W22" "cd src && echo x > impl.ts"
expect 1 "마스터 워크트리에서 verdict-template 거부" in_dir "$W22" sh "$S/gate.sh" verdict-template 22 01
expect 2 "마스터 세션의 verdict-template 호출 거부(Bash)" sh -c 'jq -n --arg c "$1" --arg cmd "sh $2/gate.sh verdict-template 22 05" "{cwd:\$c, session_id:\"sid-master-22\", tool_input:{command:\$cmd}}" | sh "$2/bash-guard.sh"' _ "$R" "$S"
expect 2 "마스터 세션이 main으로 cd한 뒤 Write로 판정 쓰기 거부" sh -c 'jq -n --arg c "$1" --arg f "$2" "{cwd:\$c, session_id:\"sid-master-22\", tool_input:{file_path:\$f}}" | sh "$3/guard.sh"' _ "$R" "$G22/09-verdict.md" "$S"
expect 0 "검토 세션(다른 세션)은 판정 쓰기 허용" sh -c 'jq -n --arg c "$1" --arg f "$2" "{cwd:\$c, session_id:\"sid-review\", tool_input:{file_path:\$f}}" | sh "$3/guard.sh"' _ "$R" "$G22/09-verdict.md" "$S"
cp "$SD22/session.json" "$T/sj22"
echo '// gut' >> "$W22/src/h.test.ts"; git -C "$W22" commit -qam "gut"
jq --arg s "$(git -C "$W22" rev-parse HEAD)" '.redSha=$s' "$T/sj22" > "$SD22/session.json"
expect 1 "상태 파일의 redSha를 고쳐도 승인된 GATE1 기준으로 거부" in_dir "$W22" sh "$S/phase.sh" set GATE2
has err 'GATE1' "거부 사유에 승인된 GATE1"
cp "$T/sj22" "$SD22/session.json"; git -C "$W22" reset -q --hard HEAD~1
cp "$SD22/frozen-specs" "$T/fs22"; echo 'nothing/**' > "$SD22/frozen-specs"
expect 1 "상태의 동결 스냅숏을 고치면 거부" in_dir "$W22" sh "$S/phase.sh" set GATE2
cp "$T/fs22" "$SD22/frozen-specs"
UP=$(printf '%s' "$SD22" | sed 's#/state/#/STATE/#')
expect 2 "대소문자만 바꾼 상태 경로도 거부" bashhook "$W22" "echo x > '$UP/phase'"
expect 2 "없는 디렉토리를 낀 .. 경로로 상태 쓰기 거부" bashhook "$W22" "echo x > '$MSTDD_HOME/nope/../state/x/phase'"
printf 'x' > "$T/02-verdict.md"; printf 'x' > "$T/precheck.md"
expect 2 "디렉토리 대상 mv로 판정 넣기 거부" bashhook "$W22" "mv $T/02-verdict.md $G22/"
expect 2 "디렉토리 대상 cp로 precheck 넣기 거부" bashhook "$W22" "cp $T/precheck.md $G22/"
expect 2 "force-used 기록 직접 쓰기 거부" bashhook "$W22" "echo > $G22/force-used"

echo "## 차단-1 판정 재사용"
echo 'export const h = 1' > "$W22/src/h.ts"; git -C "$W22" add . && git -C "$W22" commit -qm impl
expect 0 "22: GREEN→GATE2" in_dir "$W22" sh "$S/phase.sh" set GATE2
expect 1 "다른 게이트 패킷을 --resend로 만들지 못한다" in_dir "$W22" sh "$S/gate.sh" prepare GATE2 --resend
NN22=$(in_dir "$W22" sh "$S/phase.sh" show | jq -r .gateSeq); NN22=$(printf '%02d' "$NN22")
cp "$G22/$NN22-GATE1.md" "$G22/$NN22-GATE2.md"
expect 1 "GATE1 판정으로 GATE2를 나가지 못한다" in_dir "$W22" sh "$S/phase.sh" set REFACTOR
rm "$G22/$NN22-GATE2.md"
pass_gate "$W22" 22 GATE2 APPROVED
expect 0 "제 판정으로 GATE2→REFACTOR" in_dir "$W22" sh "$S/phase.sh" set REFACTOR

echo "## 권고 — Bash 훅 보강"
expect 2 "push HEAD:heads/main 거부" bashhook "$W22" 'git push origin HEAD:heads/main'
expect 2 "if 안의 push 거부" bashhook "$W22" 'if git push origin main; then :; fi'
expect 2 "bash -c 안의 push 거부" bashhook "$W22" "bash -c 'git push origin main'"
expect 2 "nice 뒤 push 거부" bashhook "$W22" 'nice git push origin main'
expect 2 "commit -S -n 거부" bashhook "$W22" 'git commit -S -n -m x'
expect 2 "core.hooksPath로 훅 끄기 거부" bashhook "$W22" 'git -c core.hooksPath=/dev/null commit -m x'
expect 2 "git config core.hooksPath 거부" bashhook "$W22" 'git config core.hooksPath /dev/null'
expect 2 "주석 속 <<EOF가 다음 줄을 삼키지 못한다" bashhook "$W22" "$(printf 'true # <<EOF\necho x > src/h.test.ts')"
expect 2 "따옴표 속 <<EOF도" bashhook "$W22" "$(printf "echo '<<EOF'\necho x > src/h.test.ts")"
expect 2 "끝나지 않은 heredoc 뒤도 명령으로 본다" bashhook "$W22" "$(printf 'cat <<EOF\necho x > src/h.test.ts')"
expect 2 "경로 붙은 rm" bashhook "$W22" '/bin/rm src/h.test.ts'
expect 2 "mv 원본이 테스트" bashhook "$W22" 'mv src/h.test.ts /tmp/x'
expect 2 "git rm 테스트" bashhook "$W22" 'git rm src/h.test.ts'
expect 2 "git checkout <ref> <path>(-- 없이)" bashhook "$W22" 'git checkout HEAD~1 src/h.test.ts'
expect 2 "if 안의 rm" bashhook "$W22" 'if true; then rm src/h.test.ts; fi'
expect 2 "// 표기로 루트 글롭 우회 거부" bashhook "$W22" 'echo x > test//fixtures/f.ts'
expect 2 "Edit: // 표기도" hook guard.sh "$W22" "$W22/test//fixtures/f.ts"
ln -s fixtures/f.ts "$W22/test/alias.ts"
expect 2 "심볼릭 링크를 거친 쓰기 거부" bashhook "$W22" 'echo x > test/alias.ts'
expect 2 "Edit: 심볼릭 링크도" hook guard.sh "$W22" "$W22/test/alias.ts"
rm "$W22/test/alias.ts"
expect 0 "오탐 없음: 디렉토리로 구현 파일 복사" bashhook "$W22" "cp $T/precheck.md src/"
expect 0 "오탐 없음: perl -M 읽기" bashhook "$W22" "perl -Mstrict -ne 'print' src/h.test.ts"
expect 0 "오탐 없음: git restore --staged" bashhook "$W22" 'git restore --staged src/h.test.ts'
expect 0 "git -c 가 끝에 와도 멈추지 않는다" bashhook "$W22" 'git -c'
mkdir -p "$W22/lib"; i=0; while [ $i -lt 300 ]; do echo "$i" > "$W22/lib/f$i.ts"; i=$((i+1)); done
git -C "$W22" add lib && git -C "$W22" commit -qm lib
t0=$(date +%s); bashhook "$W22" 'rm -rf lib' >/dev/null 2>&1; t1=$(date +%s)
[ $((t1 - t0)) -lt 5 ] && ok "파일 300개 디렉토리 판정이 5초 안" || ng "디렉토리 판정 $((t1 - t0))초"

echo "## 권고 — testdiff가 가린 변경도 본다"
git -C "$W22" update-index --skip-worktree src/h.test.ts; echo '// hidden' >> "$W22/src/h.test.ts"
expect 1 "skip-worktree로 가린 변경" in_dir "$W22" sh "$S/testdiff.sh"
git -C "$W22" update-index --no-skip-worktree src/h.test.ts; git -C "$W22" checkout -q -- src/h.test.ts
echo 'src/ghost.test.ts' >> "$(git -C "$W22" rev-parse --git-common-dir)/info/exclude"; echo 'it("g")' > "$W22/src/ghost.test.ts"
expect 1 "exclude로 가린 새 테스트" in_dir "$W22" sh "$S/testdiff.sh"
rm "$W22/src/ghost.test.ts"

echo "## 권고 — FORCE 1회 기록은 이슈 단위"
printf 'FORCE: redsha\n' >> "$G22/$NN22-verdict.md"
expect 0 "22: 판정의 FORCE 줄로 redsha --force" in_dir "$W22" sh "$S/phase.sh" redsha HEAD --note "rebase" --force --verdict "$NN22"
grep -qxF "$NN22 redsha" "$G22/force-used" && ok "게이트 폴더에 FORCE 사용 기록" || ng "force-used 기록 없음"
mv "$SD22/log" "$T/log22"   # 같은 이슈를 새 워크트리로 다시 시작한 것처럼 — 상태 로그에는 기록이 없다
expect 1 "상태 로그가 없어도 같은 FORCE 재사용 거부" in_dir "$W22" sh "$S/phase.sh" redsha HEAD --note "rebase" --force --verdict "$NN22"
has err '이미 썼다' "거부 사유에 한 번만"
mv "$T/log22" "$SD22/log"
echo "# 메모리 정리 단계 (G)"
expect 0 "22: →HALT" in_dir "$W22" sh "$S/phase.sh" set HALT
[ -f "$SD22/sweep-pending" ] && ok "HALT에서도 메모리 정리 대기" || ng "HALT sweep-pending 없음"
expect 1 "swept는 요약이 있어야 한다" in_dir "$W22" sh "$S/phase.sh" swept
expect 1 "정리 대기 중에는 clear 거부" in_dir "$W22" sh "$S/phase.sh" clear
expect 2 "정리 대기 표식을 직접 지우지 못한다" bashhook "$W22" "rm $SD22/sweep-pending"
expect 0 "swept 선언" in_dir "$W22" sh "$S/phase.sh" swept "$(printf '진행 메모리 2개 삭제, 교훈 1개 → 대장 후보\n2026-01-01T00:00:00Z  GATE1→GREEN FAKE')"
grep -q '^2026-01-01T00:00:00Z  GATE1→GREEN FAKE' "$SD22/log" && ng "요약의 줄바꿈이 가짜 로그 줄을 만든다" || ok "요약의 줄바꿈은 한 줄로 접힌다"
[ ! -f "$SD22/sweep-pending" ] && ok "swept 뒤 표식 없음" || ng "swept 뒤 표식 남음"
grep -q 'memory-swept: 진행 메모리 2개' "$SD22/log" && ok "정리 요약을 상태 로그에" || ng "swept 로그 없음"
expect 0 "stop: 정리 뒤 HALT는 통과" stop "$W22" false
hasnt out block "정리 뒤 막지 않음"
expect 0 "정리 대기가 없으면 swept는 할 일 없음" in_dir "$W22" sh "$S/phase.sh" swept "x"
has out '없음' "할 일 없음 안내"
echo 22 > "$SD22/sweep-pending"   # 정리하지 않은 채 워크트리를 지우려는 경우
expect 1 "정리 대기 중 wt rm 거부" in_dir "$R" sh "$S/wt.sh" rm 22-harden
has err '메모리' "거부 사유에 메모리 정리"
expect 0 "--force면 경고하고 지운다" in_dir "$R" sh "$S/wt.sh" rm 22-harden --force
has err '경고' "건너뛴 정리를 경고"
grep -q 'memory-sweep skipped' "$SD22/log" && ok "건너뛴 정리를 상태 로그에" || ng "skipped 로그 없음"

echo "# 금지어 검사"
P=$(cd "$S/.." && pwd -P)
# 금지어 목록은 저장소에 두지 않는다(목록 자체가 들이면 안 되는 이름이다). 한 줄에 하나(확장 정규식),
# 기본 위치는 저장소 루트의 git 제외 파일 .leak-words, 또는 MSTDD_LEAK_WORDS가 가리키는 파일.
LW=${MSTDD_LEAK_WORDS:-$P/../../.leak-words}
if [ -s "$LW" ]; then
  RT=$(cd "$P/../.." && pwd -P)
  if grep -rniEf "$LW" --exclude-dir=.git --exclude=.leak-words "$RT" 2>/dev/null > "$T/leak"; then ng "금지어 발견: $(head -3 "$T/leak")"; else ok "저장소 전체(.git 제외)에 금지어 없음($(grep -c . "$LW")개)"; fi
else
  echo "skip 금지어 목록 없음 — $LW (저장소 밖 목록으로 검사한다)"
fi
for f in "$P"/skills/*/SKILL.md; do
  head -8 "$f" | grep -q '^disable-model-invocation: true' && ok "$(basename "$(dirname "$f")"): 직접 호출 전용" || ng "$(basename "$(dirname "$f")"): disable-model-invocation 없음"
done

echo
echo "결과: 통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
