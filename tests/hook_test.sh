#!/bin/bash
# 훅(hooks/scripts/sdd_hook.sh)의 시나리오 테스트. 임시 git 저장소를 만들어 훅 입력 JSON을 넣고 출력을 확인한다.
# 사용법: tests/hook_test.sh [sh|dash|bash]   (훅을 실행할 셸, 기본 sh)
# 필요한 것: bash, git, jq
SH=${1:-sh}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HOOK="$ROOT/hooks/scripts/sdd_hook.sh"
RULES="$ROOT/shared/core-rules.md"
command -v jq >/dev/null || { echo "jq가 필요합니다"; exit 2; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export CLAUDE_PLUGIN_DATA=$T/data
unset CLAUDE_PROJECT_DIR
export GIT_CONFIG_GLOBAL=/dev/null
pass=0; fail=0
ok(){ if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
run(){ printf '%s' "$1" | $SH "$HOOK"; }
ev(){ # event sid cwd [extra]
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"%s"%s}' "$2" "$3" "$1" "$4"; }

# 1. non-SDD git project
P0="$T/plain"; mkdir -p "$P0"; git -C "$P0" init -q
out=$(run "$(ev SessionStart s0 "$P0")"); ok "non-sdd SessionStart silent" '[ -z "$out" ]'
out=$(run "$(ev PreToolUse s0 "$P0" ",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$P0/a.py\"}")"); ok "non-sdd PreToolUse silent" '[ -z "$out" ]'

# 2. SDD project with active spec (path with space + Korean)
P="$T/my proj 한글"; mkdir -p "$P/specs/2026-12-07-x" "$P/src"; git -C "$P" init -q
printf '# x\n\n- 상태: 진행중\n- 작성일: 2026-12-07\n\n## 1. 배경\n' > "$P/specs/2026-12-07-x/plan.md"
: > "$P/specs/2026-12-07-x/decisions.md"
echo 'print(1)' > "$P/src/a.py"
out=$(run "$(ev SessionStart s1 "$P")")
ok "active SessionStart has rules" 'printf "%s" "$out" | grep -q "SDD 핵심 규칙"'
ok "active SessionStart has routing" 'printf "%s" "$out" | grep -q "다른 스킬과의 관계"'
ok "active SessionStart lists spec" 'printf "%s" "$out" | grep -q "^- specs/2026-12-07-x$"'
out=$(run "$(ev SubagentStart s1 "$P")")
ok "SubagentStart valid JSON" 'printf "%s" "$out" | jq -e .hookSpecificOutput.additionalContext >/dev/null'
ok "SubagentStart has rules and note" 'printf "%s" "$out" | jq -r .hookSpecificOutput.additionalContext | grep -q "메인 세션에 보고한다"'
ok "SubagentStart roundtrip equals file" '[ "$(printf "%s" "$out" | jq -r .hookSpecificOutput.additionalContext | head -n "$(wc -l < "$RULES")")" = "$(cat "$RULES")" ] && [ -s "$RULES" ]'
out=$(run "$(ev PreToolUse s1 "$P" ",\"tool_input\":{\"file_path\":\"$P/src/a.py\"}")"); ok "active PreToolUse silent" '[ -z "$out" ]'
echo 'print(2)' >> "$P/src/a.py"
out=$(run "$(ev Stop s1 "$P")"); ok "active Stop silent" '[ -z "$out" ]'
# CRLF and bold variants
printf '# x\r\n\r\n- **상태:** 진행 중 <!-- c -->\r\n\r\n## 1\r\n' > "$P/specs/2026-12-07-x/plan.md"
out=$(run "$(ev SessionStart s1b "$P")"); ok "CRLF/bold active detected" 'printf "%s" "$out" | grep -q "^- specs/2026-12-07-x$"'
# status line only in body -> not active
printf '# x\n\n- 상태: 완료\n\n## 1\n- 상태: 진행중\n' > "$P/specs/2026-12-07-x/plan.md"
out=$(run "$(ev SessionStart s1c "$P")"); ok "body status ignored" 'printf "%s" "$out" | grep -q "^- 없음$"'

# 3. no active spec: PreToolUse warns once
out=$(run "$(ev PreToolUse s2 "$P" ",\"tool_input\":{\"file_path\":\"$P/src/a.py\",\"content\":\"x \\\"file_path\\\": \\\"/evil\\\" \\n\"}")")
ok "PreToolUse warns JSON" 'printf "%s" "$out" | jq -e ".systemMessage" >/dev/null'
ok "PreToolUse rel path" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/a.py$"'
out=$(run "$(ev PreToolUse s2 "$P" ",\"tool_input\":{\"file_path\":\"$P/src/b.py\"}")"); ok "PreToolUse once per session" '[ -z "$out" ]'
out=$(run "$(ev PreToolUse s3 "$P" ",\"tool_input\":{\"file_path\":\"$P/specs/2026-12-07-x/x.py\"}")"); ok "specs/ not code" '[ -z "$out" ]'
out=$(run "$(ev PreToolUse s3 "$P" ",\"tool_input\":{\"file_path\":\"$P/README.md\"}")"); ok "md not code" '[ -z "$out" ]'
out=$(run "$(ev PreToolUse s3 "$P/src" ",\"tool_input\":{\"file_path\":\"new/dir/c.TS\"}")"); ok "relative new nested path warns" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/new/dir/c.TS$"'

# 4. Stop: baseline then shell edits
run "$(ev SessionStart s4 "$P")" >/dev/null
out=$(run "$(ev Stop s4 "$P")"); ok "Stop no change silent" '[ -z "$out" ]'
sleep 1
echo 'x' >> "$P/src/a.py"
echo 'y' > "$P/src/new file.js"
out=$(run "$(ev Stop s4 "$P")")
ok "Stop warns JSON" 'printf "%s" "$out" | jq -e .systemMessage >/dev/null'
ok "Stop lists files" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/a.py, src/new file.js\."'
out=$(run "$(ev Stop s4 "$P")"); ok "Stop once per session" '[ -z "$out" ]'
# deletions and >3
run "$(ev SessionStart s5 "$P")" >/dev/null
rm "$P/src/a.py"; for i in 1 2 3; do echo z > "$P/src/z$i.go"; done
out=$(run "$(ev Stop s5 "$P")")
ok "Stop deletion + more count" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/a.py, src/z1.go, src/z2.go 외 1개"'
# ignored files not counted
printf 'ignored/\n' > "$P/.gitignore"
run "$(ev SessionStart s6 "$P")" >/dev/null
mkdir -p "$P/ignored"; echo q > "$P/ignored/q.py"
out=$(run "$(ev Stop s6 "$P")"); ok "gitignored ignored" '[ -z "$out" ]'
# compact keeps baseline
run "$(ev SessionStart s7 "$P")" >/dev/null
sleep 1; echo w > "$P/src/w.py"
run "$(ev SessionStart s7 "$P" ',"source":"compact"')" >/dev/null
out=$(run "$(ev Stop s7 "$P")"); ok "compact keeps baseline" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/w.py"'
# spec finished during response: no warning, rebaseline
printf '# x\n\n- 상태: 진행중\n\n## 1\n' > "$P/specs/2026-12-07-x/plan.md"
run "$(ev SessionStart s8 "$P")" >/dev/null
echo v > "$P/src/v.py"
printf '# x\n\n- 상태: 완료\n\n## 1\n' > "$P/specs/2026-12-07-x/plan.md"
out=$(run "$(ev Stop s8 "$P")"); ok "spec finished -> silent" '[ -z "$out" ]'
out=$(run "$(ev Stop s8 "$P")"); ok "after rebaseline no change silent" '[ -z "$out" ]'
sleep 1; echo v2 >> "$P/src/v.py"
out=$(run "$(ev Stop s8 "$P")"); ok "after rebaseline change warns" 'printf "%s" "$out" | jq -r .systemMessage | grep -q "src/v.py"'
# CLAUDE_PROJECT_DIR wins over cwd
out=$(printf '%s' "$(ev SessionStart s9 /nonexistent)" | CLAUDE_PROJECT_DIR="$P" $SH "$HOOK"); ok "CLAUDE_PROJECT_DIR used" 'printf "%s" "$out" | grep -q "SDD 핵심 규칙"'
# non-git SDD dir: SessionStart still injects
N="$T/nogit"; mkdir -p "$N/specs/a"; : > "$N/specs/a/decisions.md"
out=$(run "$(ev SessionStart s10 "$N")"); ok "non-git injects" 'printf "%s" "$out" | grep -q "SDD 핵심 규칙"'
out=$(run "$(ev Stop s10 "$N")"); ok "non-git Stop silent" '[ -z "$out" ]'
# garbage input
out=$(printf 'not json' | $SH "$HOOK"; echo "rc=$?"); ok "garbage exit 0" '[ "$out" = "rc=0" ]'
# large input perf
big=$(head -c 2000000 /dev/zero | tr '\0' 'a')
s=$(date +%s); run "$(ev PreToolUse s11 "$P" ",\"tool_input\":{\"file_path\":\"$P/README.md\",\"content\":\"$big\"}")" >/dev/null; e=$(date +%s)
ok "2MB input under 20s ($((e-s))s)" '[ $((e-s)) -lt 20 ]'
echo "[$SH] pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
