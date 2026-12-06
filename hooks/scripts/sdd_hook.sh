#!/bin/sh
# SDD 훅. 규칙 주입(SessionStart, SubagentStart)과 스펙 없는 코드 수정 경고(PreToolUse, Stop).
#
# PreToolUse는 Write/Edit로 고치기 전에, Stop은 셸로 고친 것까지 파일 변화를 비교해 고친 뒤에 경고한다.
# 경고 전용이므로 어떤 오류가 나도 exit 0으로 끝나 도구 실행을 막지 않는다.
#
# POSIX sh와 기본 도구(sed, awk, grep, find, git)만 쓴다. jq는 Git Bash에 없으므로 쓰지 않는다.
# 바이트 단위로 처리해야 macOS sed가 잘못된 UTF-8에서 멈추지 않고, 정렬과 comm 비교가 환경마다 같아진다.

LC_ALL=C
export LC_ALL

PLUGIN_ROOT=$(cd "$(dirname "$0")/../.." && pwd -P)
CODE_EXT='\.(py|ipynb|js|jsx|ts|tsx|mjs|cjs|svelte|vue|java|kt|kts|go|rs|c|h|cc|cpp|hpp|cs|rb|php|swift|scala|sql|sh|bash|ps1|css|scss|html)$'
NL='
'

# ---------- JSON ----------

# json_str KEY: 입력 JSON에서 KEY의 문자열 값을 꺼내 이스케이프를 푼다. 키가 없으면 빈 문자열.
# 문자열 안의 따옴표는 \"로 이스케이프되어 있으므로 "KEY"는 실제 키에만 맞는다.
json_str() {
  printf '%s' "$INPUT" \
    | sed -n -E 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' \
    | awk '{
        out = ""; n = length($0)
        for (i = 1; i <= n; i++) {
          c = substr($0, i, 1)
          if (c == "\\" && i < n) {
            i++; c = substr($0, i, 1)
            if (c == "n") c = "\n"; else if (c == "t") c = "\t"; else if (c == "r") c = "\r"
          }
          out = out c
        }
        printf "%s", out
      }'
}

# json_escape: 표준 입력을 JSON 문자열 내용으로 바꾼다(따옴표 없이). gsub의 역슬래시 해석이
# awk마다 달라서(macOS awk, Git Bash gawk) 한 글자씩 처리한다.
json_escape() {
  awk 'BEGIN { first = 1 }
    {
      if (!first) printf "\\n"
      first = 0
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (c == "\\") printf "\\\\"
        else if (c == "\"") printf "\\\""
        else if (c == "\t") printf "\\t"
        else if (c == "\r") printf "\\r"
        else printf "%s", c
      }
    }'
}

# ---------- 경로 ----------

# Windows(Git Bash)에서 오는 C:\... 경로를 /c/... 로 바꾼다.
unix_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi
}

# real_path PATH: 심볼릭 링크를 푼 절대 경로. 없는 경로는 존재하는 조상까지 풀고 나머지를 붙인다.
real_path() {
  rp_dir=$1 rp_rest=
  while [ ! -d "$rp_dir" ]; do
    rp_rest="/$(basename "$rp_dir")$rp_rest"
    rp_dir=$(dirname "$rp_dir")
  done
  rp_dir=$(cd "$rp_dir" && pwd -P) || return 1
  printf '%s%s\n' "${rp_dir%/}" "$rp_rest"
}

# find_root DIR: DIR부터 위로 올라가며 SDD 프로젝트 루트를 찾는다. git 루트에서 멈춘다.
find_root() {
  fr_d=$1
  while :; do
    for fr_f in "$fr_d"/specs/*/decisions.md; do
      [ -e "$fr_f" ] && { printf '%s\n' "$fr_d"; return 0; }
    done
    [ -e "$fr_d/.git" ] && return 1
    [ "$fr_d" = / ] && return 1
    fr_d=$(dirname "$fr_d")
  done
}

project_root() {
  pr_start=${CLAUDE_PROJECT_DIR:-$(json_str cwd)}
  [ -n "$pr_start" ] || return 1
  pr_start=$(real_path "$(unix_path "$pr_start")") || return 1
  find_root "$pr_start"
}

# active_specs ROOT: 상태가 진행중인 스펙 폴더(ROOT 기준 상대 경로)를 줄마다 출력한다.
# 본문의 같은 문구와 섞이지 않도록 첫 "## " 앞의 머리말만 본다.
active_specs() {
  for as_plan in "$1"/specs/*/plan.md; do
    [ -f "$as_plan" ] || continue
    if awk '{ sub(/\r$/, "") }
         /^## / { exit }
         /^- *(\*\*)?상태(\*\*)? *:(\*\*)? *진행 ?중 *(<!--.*)?$/ { found = 1; exit }
         END { exit !found }' "$as_plan"; then
      as_dir=${as_plan%/plan.md}
      printf '%s\n' "${as_dir#"$1"/}"
    fi
  done
}

# is_code PATH ROOT: ROOT 안의 코드 파일이고 specs/ 밖이면 참.
is_code() {
  case $1 in
    "$2"/specs/*) return 1 ;;
    "$2"/*) ;;
    *) return 1 ;;
  esac
  printf '%s\n' "$1" | grep -qiE "$CODE_EXT"
}

# ---------- 세션 상태 ----------

STATE_BASE=${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/naver-like-sdd}

# state_path KIND: 세션마다 하나인 상태 경로.
state_path() {
  printf '%s/%s/%s\n' "$STATE_BASE" "$1" "$(printf '%s' "${SID:-unknown}" | tr -c 'A-Za-z0-9_-' '_')"
}

# first_time: 세션마다 한 번만 참. 기록할 수 없으면 경고를 놓치지 않도록 참.
first_time() {
  ft_flag=$(state_path warned)
  mkdir -p "$(dirname "$ft_flag")" 2>/dev/null
  (set -C; : > "$ft_flag") 2>/dev/null && return 0
  [ -e "$ft_flag" ] && return 1
  return 0
}

# code_files ROOT: git이 아는 코드 파일(무시되지 않은 새 파일 포함)을 ROOT 기준으로 정렬해 출력한다.
# git status는 줄바꿈이 다른 체크아웃에서 모든 파일을 다시 읽어 느리므로 쓰지 않는다.
code_files() {
  cf_list=$(git -C "$1" -c core.quotepath=off ls-files --cached --others --exclude-standard) || return 1
  printf '%s\n' "$cf_list" | grep -iE "$CODE_EXT" | grep -v '^specs/' | sort -u
  return 0
}

# save_baseline ROOT ACTIVE: 비교 기준을 저장한다. 기준 시각은 marker의 수정 시각이다.
# 진행 중인 스펙이 있으면 비교하지 않으므로 파일을 조회하지 않는다.
save_baseline() {
  sb_dir=$(state_path base)
  mkdir -p "$sb_dir" 2>/dev/null || return 1
  : > "$sb_dir/marker.new" || return 1
  if [ "$2" = 0 ]; then
    if ! code_files "$1" > "$sb_dir/files.new" 2>/dev/null; then
      rm -f "$sb_dir/marker.new" "$sb_dir/files.new"
      return 1  # git 저장소가 아니면 비교하지 않는다.
    fi
  else
    : > "$sb_dir/files.new"
  fi
  printf '%s\n%s\n' "$1" "$2" > "$sb_dir/meta"
  mv -f "$sb_dir/files.new" "$sb_dir/files"
  mv -f "$sb_dir/marker.new" "$sb_dir/marker"
}

# load_baseline ROOT: 같은 루트의 기준이 있으면 BASE_ACTIVE(0|1)를 정하고 참.
load_baseline() {
  lb_dir=$(state_path base)
  [ -f "$lb_dir/meta" ] && [ -f "$lb_dir/marker" ] && [ -f "$lb_dir/files" ] || return 1
  [ "$(sed -n 1p "$lb_dir/meta")" = "$1" ] || return 1
  BASE_ACTIVE=$(sed -n 2p "$lb_dir/meta")
}

# changed_code ROOT: 기준 이후 바뀌거나 생기거나 사라진 코드 파일을 정렬해 출력한다.
changed_code() {
  cc_dir=$(state_path base)
  cc_now=$(code_files "$1") || return 0
  {
    printf '%s\n' "$cc_now" | comm -3 - "$cc_dir/files" | sed 's/^	//'
    # 파일마다 find를 띄우면 큰 저장소(특히 Git Bash)에서 느리므로 xargs로 묶는다.
    # 빈 입력이면 xargs가 인자 없이 find를 실행해 전체를 훑으므로 미리 거르고,
    # -로 시작하는 이름이 find의 옵션으로 읽히지 않게 ./를 붙인다.
    if [ -n "$cc_now" ]; then
      printf '%s\n' "$cc_now" | (
        cd "$1" || exit 0
        sed 's|^|./|' | tr '\n' '\0' | xargs -0 sh -c 'find "$@" -prune -newer "$0" 2>/dev/null' "$cc_dir/marker"
      ) | sed 's|^\./||'
    fi
  } | grep -v '^$' | sort -u
}

# cleanup: 30일 지난 세션 상태를 지운다.
cleanup() {
  for cl_kind in warned base baseline; do
    [ -d "$STATE_BASE/$cl_kind" ] || continue
    find "$STATE_BASE/$cl_kind" -mindepth 1 -maxdepth 1 -mtime +30 -exec rm -rf {} + 2>/dev/null
  done
}

spec_list() {
  if [ -n "$1" ]; then printf '%s\n' "$1" | sed 's/^/- /'; else printf -- '- 없음\n'; fi
}

# ---------- 이벤트 ----------

session_start() {
  root=$(project_root) || return 0
  specs=$(active_specs "$root")
  active=0; [ -n "$specs" ] && active=1
  # 압축은 같은 세션이 이어지는 것이므로 기준을 유지한다.
  if [ "$(json_str source)" != compact ] || ! load_baseline "$root"; then
    save_baseline "$root" "$active"
  fi
  cleanup
  # SessionStart는 JSON이 아닌 표준 출력도 Claude의 컨텍스트에 더해진다.
  cat "$PLUGIN_ROOT/shared/core-rules.md"
  printf '\n'
  cat "$PLUGIN_ROOT/shared/routing.md"
  printf '\n## 진행 중인 스펙\n'
  spec_list "$specs"
}

subagent_start() {
  root=$(project_root) || return 0
  specs=$(active_specs "$root")
  [ -n "$specs" ] || return 0
  ctx=$(
    {
      cat "$PLUGIN_ROOT/shared/core-rules.md"
      printf '\n## 진행 중인 스펙\n'
      spec_list "$specs"
      printf '\n## 서브에이전트\n'
      printf '%s\n' "맡은 일이 위 스펙과 관련될 때 적용한다. 스펙 문서의 작성을 맡지 않았다면 \`plan.md\`와 \`decisions.md\`를 직접 고치지 않고, 새로 내린 결정, 사람의 선택이 필요한 결정, 스펙과의 불일치를 결과와 함께 메인 세션에 보고한다."
    } | json_escape
  )
  printf '{"hookSpecificOutput":{"hookEventName":"SubagentStart","additionalContext":"%s"}}\n' "$ctx"
}

pre_tool_use() {
  raw=$(json_str file_path)
  [ -n "$raw" ] || raw=$(json_str notebook_path)
  [ -n "$raw" ] || return 0
  raw=$(unix_path "$raw")
  case $raw in
    /*) ;;
    *) raw="$(unix_path "$(json_str cwd)")/$raw" ;;
  esac
  path=$(real_path "$raw") || return 0
  root=$(find_root "$(dirname "$path")") || return 0
  is_code "$path" "$root" || return 0
  [ -z "$(active_specs "$root")" ] || return 0
  first_time || return 0
  rel=$(printf '%s' "${path#"$root"/}" | json_escape)
  printf '{"systemMessage":"[SDD] 진행 중인 스펙 없이 코드를 수정합니다: %s","hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"%s"}}\n' \
    "$rel" "[SDD] 진행 중인 스펙 없이 코드를 수정하고 있다. 작업은 계속하되, 사소한 수정이 아니라면 /naver-like-sdd:spec 으로 의도와 결정을 남기도록 사용자에게 제안한다."
}

stop() {
  root=$(project_root) || return 0
  active=0; [ -n "$(active_specs "$root")" ] && active=1
  if load_baseline "$root"; then has_base=1; else has_base=0; BASE_ACTIVE=; fi
  # 스펙이 진행 중이거나 이번 응답에서 막 끝났다면 변경은 그 스펙에 속한 것으로 본다.
  if [ "$active" = 1 ] || [ "$has_base" = 0 ] || [ "$BASE_ACTIVE" = 1 ]; then
    if [ "$has_base" = 0 ] || ! { [ "$active" = 1 ] && [ "$BASE_ACTIVE" = 1 ]; }; then
      save_baseline "$root" "$active"
    fi
    return 0
  fi
  [ -e "$(state_path warned)" ] && return 0
  names=$(changed_code "$root")
  [ -n "$names" ] || return 0
  first_time || return 0
  count=$(printf '%s\n' "$names" | wc -l | tr -d ' ')
  shown=$(printf '%s\n' "$names" | sed -n 1,3p | awk 'NR > 1 { printf ", " } { printf "%s", $0 }')
  more=; [ "$count" -gt 3 ] && more=" 외 $((count - 3))개"
  msg=$(printf '%s' "[SDD] 진행 중인 스펙 없이 코드가 바뀌었습니다: $shown$more. 남길 의도나 결정이 있으면 /naver-like-sdd:spec 을 사용하세요." | json_escape)
  printf '{"systemMessage":"%s"}\n' "$msg"
}

main() {
  INPUT=$(cat | tr '\n' ' ')
  SID=$(json_str session_id)
  case $(json_str hook_event_name) in
    SessionStart) session_start ;;
    SubagentStart) subagent_start ;;
    PreToolUse) pre_tool_use ;;
    Stop) stop ;;
  esac
}

main
exit 0
