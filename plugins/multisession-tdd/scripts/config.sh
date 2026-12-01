#!/bin/sh
# 저장소 설정(.claude/multisession-tdd.json, main 워크트리)을 만들고 읽는다. cwd 기준.
#   config.sh init                 예시 파일을 복사한다(이미 있으면 거부). 값은 그 뒤에 채운다.
#   config.sh check                필수 키·형식 검사
#   config.sh path | show | root | gates   (root = 상태 루트, gates = 이 저장소의 패킷 폴더)
#   config.sh get <key>            문자열은 그대로, 배열은 한 줄에 하나씩
#   config.sh pathspecs [--exclude] [-z]  testGlobs → git pathspec(:(glob)… / :(exclude,glob)…), -z는 NUL 구분(xargs -0용)
#   config.sh branch <issue> <slug>
set -u
. "$(dirname "$0")/lib.sh"
cmd=${1:-}; [ $# -gt 0 ] && shift
case "$cmd" in
  root) printf '%s\n' "$ROOT" ;;
  gates) gates_dir "$PWD" || die "git 저장소 안에서 실행하라"; echo ;;
  path) config_file "$PWD" || die "git 저장소 안에서 실행하라"; echo ;;
  init)
    f=$(config_file "$PWD") || die "git 저장소 안에서 실행하라"
    [ -f "$f" ] && die "이미 있다: $f (config.sh show)"
    mkdir -p "$(dirname "$f")"
    cp "$(dirname "$0")/../config.example.json" "$f"
    echo "$f" ;;
  show) need_config "$PWD"; jq . "$(config_file "$PWD")" ;;
  get)
    need_config "$PWD"; k=${1:?키}
    jq -r --arg k "$k" '.[$k] | if type == "array" then .[] elif type == "object" then tojson else (. // empty) end' "$(config_file "$PWD")" ;;
  pathspecs)
    need_config "$PWD"; magic="glob"; sep='\n'
    for a in "$@"; do case "$a" in --exclude) magic="exclude,glob" ;; -z) sep='\0' ;; *) die "모르는 인수 $a" ;; esac; done
    cfg "$PWD" '.testGlobs[]?' | while IFS= read -r g; do if [ -n "$g" ]; then printf ":(%s)%s$sep" "$magic" "$g"; fi; done ;;
  branch) need_config "$PWD"; render_branch "$PWD" "${1:?issue}" "${2:?slug}"; echo ;;
  check)
    need_config "$PWD"; f=$(config_file "$PWD"); bad=0
    jq empty "$f" 2>/dev/null || die "JSON 파싱 실패: $f"
    for k in checks testGlobs; do
      n=$(jq --arg k "$k" '.[$k] | if type == "array" then map(select(type == "string" and . != "")) | length else 0 end' "$f")
      [ "$n" -gt 0 ] || { echo "필수: $k — 비어 있지 않은 문자열 배열" >&2; bad=1; }
    done
    for k in base branch worktreeRoot; do
      [ -n "$(cfg "$PWD" ".$k")" ] || { echo "필수: $k" >&2; bad=1; }
    done
    wr=$(cfg "$PWD" '.worktreeRoot'); plain_path "$wr" || { echo "worktreeRoot에 셸 메타문자를 쓸 수 없다: $wr" >&2; bad=1; }
    br=$(cfg "$PWD" '.branch')
    case "$br" in *'{issue}'*'{slug}'*|*'{slug}'*'{issue}'*) ;; *) echo "branch에 {issue}와 {slug}가 모두 있어야 한다: $br" >&2; bad=1 ;; esac
    b=$(cfg "$PWD" '.base')
    case "$b" in -*|/*|*/) echo "base가 잘못됐다: $b" >&2; bad=1 ;; */*) ;; *) echo "base는 <원격>/<브랜치> 형식: $b" >&2; bad=1 ;; esac
    r=${b%%/*}; case "$r" in ''|-*) ;; *) git remote get-url -- "$r" >/dev/null 2>&1 || { echo "원격 $r 이 없다" >&2; bad=1; } ;; esac
    for k in copyOnWorktree planGlob; do
      tf=$(mktemp) || die "임시 파일을 만들지 못했다"
      cfg "$PWD" ".$k[]?" > "$tf"
      while IFS= read -r v; do [ -z "$v" ] || safe_rel "$v" || { echo "$k: 저장소 안의 상대 경로여야 한다(/, ~, .. 불가): $v" >&2; bad=1; }; done < "$tf"
      rm -f "$tf"
    done
    cfg "$PWD" '.testGlobs[]?' | while IFS= read -r g; do
      case "$g" in */*) ;; *) echo "경고: testGlobs \"$g\"에 /가 없다 — git은 루트에서만, 훅은 모든 깊이에서 맞춘다. \"**/$g\"로 쓴다." >&2 ;; esac
    done
    # 선택 키 — 있으면 형식을 본다(pr-watch.sh가 실행 전에 다시 검사한다)
    pw=$(jq -r '.prWatch.sessions // [] | if type == "array" then .[] | if type == "object" then "\(.name // "")\t\(.prompt // "")" else "\t" end else "!" end' "$f")
    [ "$pw" = "!" ] && { echo "prWatch.sessions는 배열" >&2; bad=1; }
    tf=$(mktemp) || die "임시 파일을 만들지 못했다"
    printf '%s\n' "$pw" | while IFS="$(printf '\t')" read -r nm pp; do
      [ -n "$nm$pp" ] || continue
      valid_id "$(printf '%s' "$nm" | sed -e 's/{issue}/1/g' -e 's/{pr}/1/g')" || echo "prWatch.sessions name은 영숫자와 . _ - 만({issue}·{pr} 치환): $nm" >&2
      case "$pp" in ''|*[\$\`\;\|\&\<\>\'\"\\]*) echo "prWatch.sessions prompt는 비지 않고 셸 메타문자가 없어야 한다: $pp" >&2 ;; esac
    done > "$tf" 2>&1
    [ -s "$tf" ] && { cat "$tf" >&2; bad=1; }; rm -f "$tf"
    jq -e '.prReview.authors // [] | type == "array" and all(.[]; type == "string" and test("^[A-Za-z0-9][A-Za-z0-9-]*$"))' "$f" >/dev/null || { echo "prReview.authors는 로그인 문자열 배열" >&2; bad=1; }
    [ $bad -eq 0 ] || exit 1
    echo "OK: $f" ;;
  *) sed -n '2,12p' "$0" | grep '^#'; exit 1 ;;
esac
