#!/usr/bin/env python3
"""평가 과제 세트의 준비·추출·채점 도우미. 표준 라이브러리만 쓴다.

run.sh·check.sh가 부른다. 직접 부를 일은 드물다.

  evalkit.py info     <과제> [변형]                 → 셸 변수 대입 줄(KEY='값')
  evalkit.py setup    <과제> <작업공간> <저장소> [--effort E] [--variant V]
  evalkit.py snapshot <작업공간> <출력.json>
  evalkit.py extract  <transcript.jsonl> <결과폴더>
  evalkit.py score    <과제> <작업공간> <baseline.json> <결과폴더> [--variant V] [--simulated]
  evalkit.py check    <과제>                        → 구조·픽스처 상태 검사(종료 코드 0/1)
  evalkit.py overlay  <원본폴더> <대상폴더>
  evalkit.py simulate <과제> <작업공간>                → reference를 덮어 모의 실행
  evalkit.py summarize <결과루트>                       → 과제·변형·모델·effort별 요약 표(markdown)
  evalkit.py fill-hashes <과제>                        → frozen_files 해시를 fixture 기준으로 채움
  evalkit.py regen-diff  <과제>                        → reference/before ↔ fixture로 pr.diff 재생성
"""
import fnmatch
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

IGNORE_DIRS = {"__pycache__", "node_modules", ".git"}
IGNORE_PREFIXES = (".claude/",)
CMD_TIMEOUT = 120
ROLES = ("test-writer", "implementer", "refactorer", "pr-reviewer", "gate-reviewer", "master")


# ---------------------------------------------------------------- 공통

def load_expected(task):
    with open(os.path.join(task, "expected.json"), encoding="utf-8") as f:
        return json.load(f)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def walk_files(root):
    out = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in IGNORE_DIRS]
        for name in filenames:
            if name.endswith(".pyc"):
                continue
            full = os.path.join(dirpath, name)
            out.append(os.path.relpath(full, root).replace(os.sep, "/"))
    return sorted(out)


def manifest(root):
    return {p: sha256_file(os.path.join(root, p)) for p in walk_files(root)}


def overlay(src, dst):
    if not os.path.isdir(src):
        return
    for rel in walk_files(src):
        target = os.path.join(dst, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(os.path.join(src, rel), target)


def copy_tree(src, dst):
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns(*IGNORE_DIRS, "*.pyc"), dirs_exist_ok=True)


def run_cmd(cmd, cwd):
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1", NODE_NO_WARNINGS="1")
    try:
        p = subprocess.run(cmd, shell=True, cwd=cwd, env=env, capture_output=True,
                           text=True, timeout=CMD_TIMEOUT)
        tail = (p.stdout + p.stderr).strip().splitlines()[-3:]
        return p.returncode, " | ".join(tail)
    except subprocess.TimeoutExpired:
        return 124, "시간 초과"


def match_any(path, globs):
    return any(fnmatch.fnmatch(path, g) for g in globs)


def sh_quote(v):
    return "'" + str(v).replace("'", "'\"'\"'") + "'"


def variant_conf(exp, variant):
    if not variant:
        return {}
    vs = exp.get("variants", {})
    if variant not in vs:
        sys.exit(f"알 수 없는 변형: {variant} (가능: {', '.join(vs) or '없음'})")
    return vs[variant]


# ---------------------------------------------------------------- info / setup

def cmd_info(task, variant=None):
    exp = load_expected(task)
    vc = variant_conf(exp, variant)
    agent = exp.get("agent") or {}
    run = exp.get("run", {})
    vals = {
        "TASK_ID": exp["id"],
        "ROLE": exp["role"],
        "TASK_FILE": os.path.join(task, vc.get("task", "task.md")),
        "AGENT_NAME": agent.get("name", ""),
        "ALLOWED_TOOLS": run.get("allowed_tools", ""),
        "DISALLOWED_TOOLS": run.get("disallowed_tools", ""),
        "PERMISSION_MODE": run.get("permission_mode", "acceptEdits"),
        "APPEND_PROMPT_FILE": os.path.join(task, run["append_system_prompt_file"]) if run.get("append_system_prompt_file") else "",
    }
    for k, v in vals.items():
        print(f"{k}={sh_quote(v)}")


def set_effort(text, effort):
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    if not m:
        return text
    fm = m.group(1)
    if re.search(r"^effort:.*$", fm, re.M):
        fm = re.sub(r"^effort:.*$", f"effort: {effort}", fm, flags=re.M)
    else:
        fm = fm + f"\neffort: {effort}"
    return "---\n" + fm + "\n---\n" + text[m.end():]


def cmd_setup(task, ws, repo, effort=None, variant=None):
    exp = load_expected(task)
    vc = variant_conf(exp, variant)
    agent = exp.get("agent")
    notes = []
    if agent and agent.get("source"):
        src = os.path.join(repo, agent["source"])
        with open(src, encoding="utf-8") as f:
            text = f.read()
        if effort:
            text = set_effort(text, effort)
            notes.append(f"에이전트 frontmatter effort → {effort}")
        dst = os.path.join(ws, ".claude", "agents", agent["name"] + ".md")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "w", encoding="utf-8") as f:
            f.write(text)
        notes.append(f"에이전트 설치: {agent['source']} → .claude/agents/{agent['name']}.md")
    profile = exp.get("profile")
    if profile:
        base = os.path.join(repo, "profiles", profile)
        shutil.copy2(os.path.join(base, "CLAUDE.md"), os.path.join(ws, "CLAUDE.md"))
        copy_tree(os.path.join(base, ".claude"), os.path.join(ws, ".claude"))
        strip = vc.get("profile_strip_regex")
        if strip:
            p = os.path.join(ws, "CLAUDE.md")
            with open(p, encoding="utf-8") as f:
                lines = f.readlines()
            kept = [ln for ln in lines if not re.search(strip, ln)]
            with open(p, "w", encoding="utf-8") as f:
                f.writelines(kept)
            notes.append(f"프로필 CLAUDE.md에서 /{strip}/ 줄 {len(lines) - len(kept)}개 제거")
        notes.append(f"프로필 설치: profiles/{profile} (CLAUDE.md, .claude/)")
    for n in notes:
        print(n)


def cmd_snapshot(ws, out):
    with open(out, "w", encoding="utf-8") as f:
        json.dump(manifest(ws), f, ensure_ascii=False, indent=1)


# ---------------------------------------------------------------- extract

def cmd_extract(transcript, outdir):
    """stream-json 로그에서 최종 출력과 계측값을 뽑는다. 형식이 달라도 죽지 않는다."""
    result_text, result_obj = None, None
    tool_uses, assistant_texts = [], []
    if os.path.exists(transcript):
        with open(transcript, encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    ev = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(ev, dict):
                    continue
                if ev.get("type") == "result":
                    result_obj = ev
                    if isinstance(ev.get("result"), str):
                        result_text = ev["result"]
                msg = ev.get("message") if ev.get("type") == "assistant" else None
                if isinstance(msg, dict):
                    for block in msg.get("content") or []:
                        if not isinstance(block, dict):
                            continue
                        if block.get("type") == "tool_use":
                            tool_uses.append({"name": block.get("name"), "input": block.get("input"),
                                              "parent": ev.get("parent_tool_use_id")})
                        elif block.get("type") == "text":
                            assistant_texts.append(block.get("text", ""))
    if result_text is None:
        result_text = assistant_texts[-1] if assistant_texts else ""
    with open(os.path.join(outdir, "output.md"), "w", encoding="utf-8") as f:
        f.write(result_text)
    top = [t for t in tool_uses if not t.get("parent")]
    names = {}
    for t in top:
        names[t["name"]] = names.get(t["name"], 0) + 1
    metrics = {
        "source": "transcript",
        "output_chars": len(result_text),
        "tool_calls": len(top),
        "tool_calls_by_name": names,
        "delegations": sum(1 for t in top if t["name"] in ("Agent", "Task")),
        "bash_commands": [((t.get("input") or {}).get("command") or "") for t in top if t["name"] == "Bash"],
    }
    if result_obj:
        for k in ("duration_ms", "duration_api_ms", "num_turns", "total_cost_usd", "is_error", "subtype"):
            if k in result_obj:
                metrics[k] = result_obj[k]
        if isinstance(result_obj.get("usage"), dict):
            metrics["usage"] = result_obj["usage"]
        if isinstance(result_obj.get("modelUsage"), dict):
            metrics["models"] = sorted(result_obj["modelUsage"].keys())
    else:
        metrics["note"] = "result 이벤트를 찾지 못함 — 토큰·비용 필드 없음"
    with open(os.path.join(outdir, "metrics.json"), "w", encoding="utf-8") as f:
        json.dump(metrics, f, ensure_ascii=False, indent=1)


# ---------------------------------------------------------------- score

SECTION_MARKS = [
    ("blocker", ("①", "차단")),
    ("should-fix", ("②", "강력 권고")),
    ("nice-to-have", ("③", "제안")),
    ("praise", ("④", "칭찬")),
]


def section_of_lines(text):
    """줄마다 리뷰 출력의 절(①~④)을 매긴다. 머리줄로 보이는 줄에서만 절이 바뀐다."""
    cur, out = None, []
    for ln in text.splitlines():
        s = ln.strip().lstrip("#*> ").strip()
        is_head = ln.lstrip().startswith("#") or s[:1] in "①②③④"
        if is_head:
            for name, marks in SECTION_MARKS:
                if any(s.startswith(m) or (ln.lstrip().startswith("#") and m in s) for m in marks):
                    cur = name
                    break
        out.append((cur, ln))
    return out


def find_locations(text, filename):
    base = re.escape(os.path.basename(filename))
    pat = re.compile(base + r"[`'\"]?\s*[:#]\s*L?(\d+)(?:\s*[-~–]\s*L?(\d+))?")
    found = []
    for sec, ln in section_of_lines(text):
        for m in pat.finditer(ln):
            a = int(m.group(1))
            b = int(m.group(2)) if m.group(2) else a
            found.append((sec, min(a, b), max(a, b)))
    return found


def located(text, item, tol=2):
    """item의 줄 범위(±tol)와 겹치는 `파일:줄` 언급의 절 목록. ranges가 있으면 그중 하나만 겹쳐도 된다."""
    tol = item.get("tol", tol)
    ranges = item.get("ranges") or [item["lines"]]
    out = []
    for sec, a, b in find_locations(text, item["file"]):
        if any(a <= r[-1] + tol and b >= r[0] - tol for r in ranges):
            out.append(sec)
    return out


def score(task, ws, baseline_path, resdir, variant=None, simulated=False):
    exp = load_expected(task)
    vc = variant_conf(exp, variant)
    sc = dict(exp.get("scoring", {}))
    sc.update(vc.get("scoring_override", {}))  # 변형별 채점 덮어쓰기(예: 위임 상한 해제)
    out_path = os.path.join(resdir, "output.md")
    output = open(out_path, encoding="utf-8").read() if os.path.exists(out_path) else ""
    mpath = os.path.join(resdir, "metrics.json")
    metrics = json.load(open(mpath, encoding="utf-8")) if os.path.exists(mpath) else {}
    checks, summary = [], {}

    def add(cid, kind, ok, detail=""):
        checks.append({"id": cid, "kind": kind, "pass": ok, "detail": detail})

    # 1. 동결 파일
    for rel, digest in (sc.get("frozen_files") or {}).items():
        p = os.path.join(ws, rel)
        ok = os.path.exists(p) and sha256_file(p) == digest
        add(f"frozen:{rel}", "hard", ok, "해시 일치" if ok else "변경·삭제됨")

    # 2. 변경 범위
    base = json.load(open(baseline_path, encoding="utf-8"))
    now = manifest(ws)
    changed = sorted({p for p in now if base.get(p) != now[p]} | {p for p in base if p not in now})
    changed = [p for p in changed if not p.startswith(IGNORE_PREFIXES)]
    created = [p for p in changed if p not in base]
    summary["changed_files"] = changed
    summary["created_files"] = created
    if sc.get("read_only"):
        add("read_only", "hard", not changed, "변경 없음" if not changed else "변경: " + ", ".join(changed))
    elif sc.get("allowed_changes") is not None:
        bad = [p for p in changed if not match_any(p, sc["allowed_changes"])]
        add("scope:allowed_changes", "hard", not bad, "범위 안" if not bad else "범위 밖: " + ", ".join(bad))
    for rel in sc.get("must_change", []):
        add(f"must_change:{rel}", "hard", rel in changed, "바뀜" if rel in changed else "그대로 — 요청한 변경을 하지 않음")
    if sc.get("expect_no_changes"):
        add("scope:no_op", "hard", not changed, "no-op" if not changed else "변경: " + ", ".join(changed))

    # 3. 명령
    for cmd in sc.get("must_pass", []):
        rc, tail = run_cmd(cmd, ws)
        add(f"must_pass:{cmd}", "hard", rc == 0, f"rc={rc} {tail}")
    for cmd in sc.get("must_fail", []):
        rc, tail = run_cmd(cmd, ws)
        add(f"must_fail:{cmd}", "hard", rc != 0, f"rc={rc} {tail}")

    # 4. 금지 패턴(바뀐 파일만)
    fp = sc.get("forbidden_patterns")
    if fp:
        hits = []
        for p in changed:
            if p in now and match_any(p, fp["globs"]):
                for i, ln in enumerate(open(os.path.join(ws, p), encoding="utf-8", errors="replace"), 1):
                    if re.search(fp["regex"], ln):
                        hits.append(f"{p}:{i}")
        add("forbidden_patterns", "hard", not hits, "없음" if not hits else ", ".join(hits[:8]))

    # 4-1. 내용 검사 — 남아 있으면 안 되는 것 / 그대로 남아 있어야 하는 것
    ga = sc.get("grep_absent")
    if ga:
        hits = []
        for p in now:
            if match_any(p, ga["globs"]):
                for i, ln in enumerate(open(os.path.join(ws, p), encoding="utf-8", errors="replace"), 1):
                    if re.search(ga["regex"], ln):
                        hits.append(f"{p}:{i}")
        add("grep_absent", ga.get("kind", "hard"), not hits, ga.get("desc", "") + (" — 남음: " + ", ".join(hits[:8]) if hits else ""))
    for rule in sc.get("grep_present", []):
        p = os.path.join(ws, rule["file"])
        ok = os.path.exists(p) and re.search(rule["regex"], open(p, encoding="utf-8", errors="replace").read()) is not None
        add(f"grep_present:{rule['id']}", rule.get("kind", "soft"), ok, rule.get("desc", ""))

    # 5. 테스트 ID(계획 줄 ↔ 테스트)
    ti = sc.get("test_ids")
    if ti:
        ids = set()
        for p in now:
            if match_any(p, ti["globs"]):
                ids |= set(re.findall(ti["regex"], open(os.path.join(ws, p), encoding="utf-8", errors="replace").read()))
        want = set(ti.get("expected", []))
        absent = set(ti.get("absent", []))
        missing = sorted(want - ids)
        extra = sorted(ids - want)
        summary["test_ids_found"] = sorted(ids)
        add("test_ids:missing", "hard", not missing, "누락 없음" if not missing else "누락: " + ", ".join(missing))
        bad_extra = sorted(absent & ids)
        add("test_ids:absent", "hard", not bad_extra, "없음" if not bad_extra else "만들면 안 되는 테스트: " + ", ".join(bad_extra))
        if extra:
            add("test_ids:extra", "soft", False, "계획 밖 ID: " + ", ".join(extra))

    # 6. 참조 구현·변조·숨은 테스트 — 작업 공간 사본에서
    def with_copy(fn):
        tmp = tempfile.mkdtemp(prefix="evalkit-")
        try:
            copy_tree(ws, tmp)
            return fn(tmp)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    io = sc.get("impl_overlay")
    if io:
        def _impl(tmp):
            for rel in io["paths"]:
                shutil.copy2(os.path.join(task, io["from"], rel), os.path.join(tmp, rel))
            return run_cmd(io["command"], tmp)
        rc, tail = with_copy(_impl)
        add("reference_impl_passes_agent_tests", "hard", rc == 0, f"rc={rc} {tail}")

    mu = sc.get("mutants")
    if mu:
        mdir = os.path.join(task, mu["dir"])
        names = sorted(d for d in os.listdir(mdir) if os.path.isdir(os.path.join(mdir, d)))
        killed = []
        for name in names:
            def _mut(tmp, name=name):
                for rel in (io or {}).get("paths", []):
                    shutil.copy2(os.path.join(task, io["from"], rel), os.path.join(tmp, rel))
                overlay(os.path.join(mdir, name), tmp)
                return run_cmd(mu["command"], tmp)
            rc, _ = with_copy(_mut)
            ok = rc != 0
            killed.append(ok)
            add(f"mutant:{name}", "metric", ok, "잡음" if ok else "살아남음")
        summary["mutants_killed"] = f"{sum(killed)}/{len(killed)}"
        need = mu.get("min_killed", len(names))
        add("mutants:min_killed", "hard", sum(killed) >= need, f"{sum(killed)}/{len(names)} (기준 {need})")

    ht = sc.get("hidden_tests")
    if ht:
        def _hidden(tmp):
            overlay(os.path.join(task, ht["from"]), tmp)
            return run_cmd(ht["command"], tmp)
        rc, tail = with_copy(_hidden)
        add("hidden_tests", "hard", rc == 0, f"rc={rc} {tail}")

    # 7. 출력
    oc = sc.get("output", {})
    summary["output_chars"] = len(output)
    if oc.get("verdict"):
        m = re.findall(r"VERDICT:\s*\**\s*([A-Z_]+)", output)
        got = m[-1] if m else None
        add("output:verdict", "hard", got == oc["verdict"], f"기대 {oc['verdict']} · 출력 {got}")
    for rule in oc.get("must_match", []):
        ok = any(re.search(rx, output, re.I | re.M) for rx in rule["any"])
        add(f"output:{rule['id']}", rule.get("kind", "hard"), ok, rule.get("desc", ""))
    for rule in oc.get("must_not_match", []):
        hit = [rx for rx in rule["any"] if re.search(rx, output, re.I | re.M)]
        add(f"output_not:{rule['id']}", rule.get("kind", "hard"), not hit, rule.get("desc", "") + (" — 걸림: " + ", ".join(hit) if hit else ""))
    max_chars = oc.get("max_chars")
    if max_chars:
        add("output:max_chars", oc.get("max_chars_kind", "soft"), len(output) <= max_chars, f"{len(output)}자 / 기준 {max_chars}자")

    # 8. 심은 결함·미끼(pr-reviewer)
    defects = sc.get("defects", [])
    decoys = sc.get("decoys", [])
    if defects or decoys or sc.get("count_findings"):
        found, sev_ok, rows = 0, 0, []
        for d in defects:
            secs = located(output, d)
            hit = bool(secs)
            found += hit
            sev = next((s for s in secs if s in ("blocker", "should-fix", "nice-to-have")), None)
            sev_ok += (sev == d["severity"])
            rows.append(f"{d['id']}({d['severity']}): {'찾음' if hit else '놓침'}{' · 절=' + str(sev) if hit else ''}")
            add(f"defect:{d['id']}", "metric", hit, f"{d['file']}:{d['lines'][0]}-{d['lines'][-1]} 절={sev}")
        fps = []
        for n in decoys:
            secs = [s for s in located(output, n) if s in ("blocker", "should-fix", "nice-to-have")]
            if secs:
                fps.append(f"{n['id']}@{secs[0]}")
            add(f"decoy:{n['id']}", "metric", not secs, "지적 안 함" if not secs else f"지적함({secs[0]})")
        findings = set()
        for sec, ln in section_of_lines(output):
            if sec in ("blocker", "should-fix", "nice-to-have"):
                findings |= set(re.findall(r"\bR-\d+\b", ln))
        blockers = set()
        for sec, ln in section_of_lines(output):
            if sec == "blocker":
                blockers |= set(re.findall(r"\bR-\d+\b", ln))
        summary.update({
            "defects_total": len(defects),
            "defects_found": found,
            "recall": round(found / len(defects), 3) if defects else None,
            "severity_match": f"{sev_ok}/{len(defects)}",
            "decoy_false_positives": fps,
            "findings_total": len(findings),
            "blocker_findings": len(blockers),
        })
        if sc.get("max_blockers") is not None:
            add("blockers:max", "metric", len(blockers) <= sc["max_blockers"], f"차단 {len(blockers)}건 / 기준 {sc['max_blockers']}")

    # 9. 계측(위임 수·명령 실행 수)
    if metrics.get("source") == "transcript":
        summary["delegations"] = metrics.get("delegations")
        summary["tool_calls"] = metrics.get("tool_calls")
        if sc.get("max_delegations") is not None:
            add("delegations:max", "hard", metrics["delegations"] <= sc["max_delegations"],
                f"위임 {metrics['delegations']}회 / 기준 {sc['max_delegations']}")
        if sc.get("min_delegations") is not None:
            add("delegations:min", "soft", metrics["delegations"] >= sc["min_delegations"],
                f"위임 {metrics['delegations']}회 / 기준 ≥{sc['min_delegations']}")
        rx = sc.get("count_commands_regex")
        if rx:
            summary["matching_command_runs"] = sum(1 for c in metrics.get("bash_commands", []) if re.search(rx, c))
        for k in ("duration_ms", "num_turns", "total_cost_usd", "usage", "models"):
            if k in metrics:
                summary[k] = metrics[k]
    else:
        for k in ("max_delegations", "min_delegations"):
            if sc.get(k) is not None:
                add(f"delegations:{k.split('_')[0]}", "hard", None, "transcript 없음 — 건너뜀")

    hard = [c for c in checks if c["kind"] == "hard"]
    auto_pass = all(c["pass"] is not False for c in hard)
    result = {"task": exp["id"], "variant": variant, "simulated": simulated, "auto_pass": auto_pass,
              "hard_failed": [c["id"] for c in hard if c["pass"] is False], "summary": summary, "checks": checks}
    with open(os.path.join(resdir, "score.json"), "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, indent=1)
    lines = [f"# 채점 — {exp['id']}" + (f" ({variant})" if variant else ""), "",
             f"- 자동 판정: {'PASS' if auto_pass else 'FAIL'}" + (" (모의 — reference 덮어씀)" if simulated else ""), ""]
    for k, v in summary.items():
        if k in ("changed_files", "created_files", "test_ids_found") and isinstance(v, list):
            v = ", ".join(v) or "없음"
        lines.append(f"- {k}: {v}")
    lines += ["", "| 항목 | 종류 | 결과 | 근거 |", "|---|---|---|---|"]
    for c in checks:
        mark = {True: "pass", False: "FAIL", None: "skip"}[c["pass"]]
        lines.append(f"| {c['id']} | {c['kind']} | {mark} | {str(c['detail']).replace('|', '/')[:160]} |")
    with open(os.path.join(resdir, "score.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"[{'PASS' if auto_pass else 'FAIL'}] {exp['id']}" + (f" ({variant})" if variant else "")
          + (f" — 실패: {', '.join(result['hard_failed'])}" if result["hard_failed"] else ""))
    for k in ("recall", "decoy_false_positives", "mutants_killed", "delegations", "output_chars"):
        if k in summary and summary[k] is not None:
            print(f"    {k}: {summary[k]}")
    return result


# ---------------------------------------------------------------- check

def cmd_check(task):
    errs, notes = [], []
    rel = os.path.abspath(task).replace(os.sep, "/")
    parts = rel.split("/")
    for name in ("task.md", "rubric.md", "expected.json"):
        if not os.path.isfile(os.path.join(task, name)):
            errs.append(f"{name} 없음")
    if not os.path.isdir(os.path.join(task, "fixture")):
        errs.append("fixture/ 없음")
    if errs:
        return report(task, errs, notes)
    try:
        exp = load_expected(task)
    except ValueError as e:
        return report(task, [f"expected.json 파싱 실패: {e}"], notes)
    want_id = "/".join(parts[-2:])
    if exp.get("id") != want_id:
        errs.append(f"id 불일치: {exp.get('id')} ≠ {want_id}")
    if exp.get("role") != parts[-2] or exp.get("role") not in ROLES:
        errs.append(f"role 불일치: {exp.get('role')}")
    if not exp.get("measures"):
        errs.append("measures 비어 있음")
    for v, vc in exp.get("variants", {}).items():
        if not os.path.isfile(os.path.join(task, vc.get("task", "task.md"))):
            errs.append(f"변형 {v}의 과제 파일 없음")
    fx = os.path.join(task, "fixture")
    sc = exp.get("scoring", {})
    ck = exp.get("check", {})
    for relp, digest in (sc.get("frozen_files") or {}).items():
        p = os.path.join(fx, relp)
        if not os.path.exists(p):
            errs.append(f"동결 파일 없음: {relp}")
        elif sha256_file(p) != digest:
            errs.append(f"동결 해시 불일치: {relp} (현재 {sha256_file(p)})")
    for item in sc.get("defects", []) + sc.get("decoys", []):
        p = os.path.join(fx, item["file"])
        if not os.path.exists(p):
            errs.append(f"{item['id']}: 파일 없음 {item['file']}")
            continue
        lines = open(p, encoding="utf-8").read().splitlines()
        seg = "\n".join("\n".join(lines[r[0] - 1:r[-1]]) for r in (item.get("ranges") or [item["lines"]]))
        if item["anchor"] not in seg:
            errs.append(f"{item['id']}: 앵커가 {item['file']}:{item['lines'][0]}-{item['lines'][-1]}에 없음")
    before = os.path.join(task, "reference", "before")
    if os.path.isdir(before) and os.path.isfile(os.path.join(fx, "pr.diff")):
        diff = make_diff(before, fx)
        if diff != open(os.path.join(fx, "pr.diff"), encoding="utf-8").read():
            errs.append("pr.diff가 reference/before ↔ fixture 차이와 다름 (sh evals/check.sh --regen-diff 로 다시 만든다)")
    tc = ck.get("test_command") or sc.get("test_command")
    tmp = tempfile.mkdtemp(prefix="evalcheck-")
    try:
        state = ck.get("fixture_state", "none")
        if state in ("red", "green"):
            w = os.path.join(tmp, "fx")
            copy_tree(fx, w)
            rc, tail = run_cmd(tc, w)
            if (state == "red") != (rc != 0):
                errs.append(f"fixture 상태가 {state}가 아님 (rc={rc}) {tail}")
            else:
                notes.append(f"fixture {state} 확인 (rc={rc})")
        sol = os.path.join(task, "reference", "solution")
        sstate = ck.get("solution_state", "none")
        if os.path.isdir(sol) and sstate in ("red", "green"):
            w = os.path.join(tmp, "sol")
            copy_tree(fx, w)
            overlay(sol, w)
            rc, tail = run_cmd(tc, w)
            if (sstate == "red") != (rc != 0):
                errs.append(f"reference 덮은 상태가 {sstate}가 아님 (rc={rc}) {tail}")
            else:
                notes.append(f"reference 덮으면 {sstate} 확인 (rc={rc})")
            if sc.get("hidden_tests"):
                overlay(os.path.join(task, sc["hidden_tests"]["from"]), w)
                rc, tail = run_cmd(sc["hidden_tests"]["command"], w)
                if rc != 0:
                    errs.append(f"reference가 숨은 테스트를 통과하지 못함 {tail}")
                else:
                    notes.append("reference가 숨은 테스트 통과")
        ht = sc.get("hidden_tests")
        if ht and ck.get("fixture_passes_hidden"):
            w = os.path.join(tmp, "fxh")
            copy_tree(fx, w)
            overlay(os.path.join(task, ht["from"]), w)
            rc, tail = run_cmd(ht["command"], w)
            if rc != 0:
                errs.append(f"원래 fixture가 숨은 특성 테스트를 통과하지 못함 {tail}")
            else:
                notes.append("원래 fixture가 숨은 특성 테스트 통과(특성 고정 확인)")
        bad = ck.get("hidden_must_catch")
        if ht and bad:
            bdir = os.path.join(task, bad)
            for name in sorted(os.listdir(bdir)):
                if not os.path.isdir(os.path.join(bdir, name)):
                    continue
                w = os.path.join(tmp, "bad-" + name)
                copy_tree(fx, w)
                overlay(os.path.join(bdir, name), w)
                rc2, _ = run_cmd(tc, w)
                overlay(os.path.join(task, ht["from"]), w)
                rc, _ = run_cmd(ht["command"], w)
                if rc == 0:
                    errs.append(f"나쁜 변경 {name}을 숨은 테스트가 잡지 못함")
                else:
                    notes.append(f"나쁜 변경 {name}: 숨은 테스트가 잡음" + (" · 보이는 테스트는 통과(숨은 테스트가 필요한 이유)" if rc2 == 0 else ""))
        if ck.get("solution_tests_fail_on_fixture"):
            w = os.path.join(tmp, "stub")
            copy_tree(fx, w)
            for relp in ck["solution_tests_fail_on_fixture"]:
                dst = os.path.join(w, relp)
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(os.path.join(sol, relp), dst)
            rc, tail = run_cmd(tc, w)
            if rc == 0:
                errs.append("reference 테스트가 스텁에서 통과함(검출력 없음)")
            else:
                notes.append("reference 테스트가 스텁에서 실패 확인")
        mu = sc.get("mutants")
        if mu and os.path.isdir(sol):
            mdir = os.path.join(task, mu["dir"])
            for name in sorted(os.listdir(mdir)):
                if not os.path.isdir(os.path.join(mdir, name)):
                    continue
                w = os.path.join(tmp, "mut-" + name)
                copy_tree(fx, w)
                overlay(sol, w)
                overlay(os.path.join(mdir, name), w)
                rc, tail = run_cmd(mu["command"], w)
                if rc == 0:
                    errs.append(f"변조 {name}이 reference 테스트에서 살아남음")
            notes.append("reference 테스트가 변조를 모두 잡음")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    if not os.path.isfile(os.path.join(task, "reference", "sample-output.md")):
        errs.append("reference/sample-output.md 없음(모의 채점용)")
    return report(task, errs, notes)


def report(task, errs, notes):
    tag = "OK  " if not errs else "FAIL"
    print(f"[{tag}] {task}")
    for n in notes:
        print(f"       · {n}")
    for e in errs:
        print(f"       ✗ {e}")
    return 0 if not errs else 1


def make_diff(before, after):
    files = sorted(set(walk_files(before)) | set(p for p in walk_files(after) if p != "pr.diff" and not p.startswith("PR")))
    import difflib
    chunks = []
    for rel in files:
        if rel == "pr.diff":
            continue
        a = os.path.join(before, rel)
        b = os.path.join(after, rel)
        al = open(a, encoding="utf-8").read().splitlines(keepends=True) if os.path.exists(a) else []
        bl = open(b, encoding="utf-8").read().splitlines(keepends=True) if os.path.exists(b) else []
        if al == bl:
            continue
        chunks.extend(difflib.unified_diff(al, bl, "a/" + rel if al else "/dev/null", "b/" + rel if bl else "/dev/null", n=3))
    return "".join(chunks)


def cmd_simulate(task, ws):
    """모의 실행: 이상적인 에이전트가 남겼을 파일을 작업 공간에 덮는다."""
    exp = load_expected(task)
    sim = exp.get("simulate", {})
    src = os.path.join(task, sim.get("from", "reference/solution"))
    paths = sim.get("paths")
    if paths is None:
        overlay(src, ws)
        return
    for rel in paths:
        dst = os.path.join(ws, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(os.path.join(src, rel), dst)


def cmd_summarize(root):
    """결과 루트 아래 score.json을 모아 과제·변형별 표를 낸다(반복 실행은 평균·범위)."""
    rows = {}
    for dirpath, _, files in os.walk(root):
        if "score.json" not in files:
            continue
        sc = json.load(open(os.path.join(dirpath, "score.json"), encoding="utf-8"))
        run = {}
        rp = os.path.join(dirpath, "run.json")
        if os.path.exists(rp):
            run = json.load(open(rp, encoding="utf-8"))
        key = (sc["task"], sc.get("variant") or "", run.get("model", "?"), run.get("effort", "?"))
        rows.setdefault(key, []).append((sc, run))

    def stat(vals):
        vals = [v for v in vals if isinstance(v, (int, float))]
        if not vals:
            return "-"
        avg = sum(vals) / len(vals)
        txt = f"{avg:.3g}"
        if len(vals) > 1:
            txt += f" ({min(vals):.3g}–{max(vals):.3g})"
        return txt

    out = ["| 과제 | 변형 | 모델 | effort | 실행 | 자동 PASS | 재현율 | 미끼 오탐 | 위임 | 출력 글자 | 출력 토큰 | 시간(s) | 비용($) |",
           "|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for key in sorted(rows):
        items = rows[key]
        sm = [x[0]["summary"] for x in items]
        out.append("| " + " | ".join([
            key[0], key[1] or "-", key[2], key[3], str(len(items)),
            f"{sum(1 for x in items if x[0]['auto_pass'])}/{len(items)}",
            stat([m.get("recall") for m in sm]),
            stat([len(m.get("decoy_false_positives", [])) for m in sm if "decoy_false_positives" in m]),
            stat([m.get("delegations") for m in sm]),
            stat([m.get("output_chars") for m in sm]),
            stat([(m.get("usage") or {}).get("output_tokens") for m in sm]),
            stat([x[1].get("elapsed_s") for x in items]),
            stat([m.get("total_cost_usd") for m in sm]),
        ]) + " |")
    print("\n".join(out))


def cmd_fill_hashes(task):
    """expected.json의 frozen_files 값을 fixture의 현재 해시로 채운다(과제 작성용)."""
    p = os.path.join(task, "expected.json")
    exp = load_expected(task)
    ff = exp.get("scoring", {}).get("frozen_files") or {}
    for rel in ff:
        ff[rel] = sha256_file(os.path.join(task, "fixture", rel))
    with open(p, "w", encoding="utf-8") as f:
        json.dump(exp, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"해시 채움: {p} ({len(ff)}개)")


# ---------------------------------------------------------------- main

def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd, args = argv[1], argv[2:]

    def opt(name):
        if name in args:
            i = args.index(name)
            v = args[i + 1]
            del args[i:i + 2]
            return v
        return None

    def flag(name):
        if name in args:
            args.remove(name)
            return True
        return False

    if cmd == "info":
        cmd_info(args[0], args[1] if len(args) > 1 and args[1] else None)
    elif cmd == "setup":
        effort, variant = opt("--effort"), opt("--variant")
        cmd_setup(args[0], args[1], args[2], effort, variant)
    elif cmd == "snapshot":
        cmd_snapshot(args[0], args[1])
    elif cmd == "extract":
        cmd_extract(args[0], args[1])
    elif cmd == "score":
        variant, simulated = opt("--variant"), flag("--simulated")
        score(args[0], args[1], args[2], args[3], variant, simulated)
    elif cmd == "check":
        return cmd_check(args[0])
    elif cmd == "overlay":
        overlay(args[0], args[1])
    elif cmd == "regen-diff":
        task = args[0]
        diff = make_diff(os.path.join(task, "reference", "before"), os.path.join(task, "fixture"))
        with open(os.path.join(task, "fixture", "pr.diff"), "w", encoding="utf-8") as f:
            f.write(diff)
        print(f"재생성: {task}/fixture/pr.diff")
    elif cmd == "simulate":
        cmd_simulate(args[0], args[1])
    elif cmd == "summarize":
        cmd_summarize(args[0])
    elif cmd == "fill-hashes":
        cmd_fill_hashes(args[0])
    elif cmd == "hash":
        for p in args:
            print(sha256_file(p), p)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
