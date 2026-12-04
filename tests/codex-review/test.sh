#!/usr/bin/env bash
# Tests for claude/skills/codex-review/scripts/codex-guard.sh.
set -uo pipefail

guard="$(cd "$(dirname "$0")/../.." && pwd)/claude/skills/codex-review/scripts/codex-guard.sh"
tmp="$(mktemp -d)"
trap 'pkill -f "codex exec guard-test-other" 2>/dev/null; rm -rf "$tmp"' EXIT
export GUARD_INTERVAL=1
fail=0

# rollout <dir> <used_percent> <resets_at>
rollout() {
  mkdir -p "$1"
  printf '{"payload":{"rate_limits":{"primary":{"used_percent":%s,"window_minutes":300,"resets_at":%s}}}}\n' \
    "$2" "$3" > "$1/rollout-$(date +%s%N)-$RANDOM.jsonl"
}

check() {
  local name=$1 want=$2 got=$3
  if [ "$got" != "$want" ]; then echo "FAIL $name: want $want, got $got" >&2; fail=1; else echo "ok $name"; fi
}

future=$(( $(date +%s) + 3600 ))
past=$(( $(date +%s) - 60 ))

# 1. Plan at or above start_max: refuses, command never runs.
rollout "$tmp/s1" 50 "$future"
"$guard" -s "$tmp/s1" -m 40 -x 80 -- touch "$tmp/ran1" 2>/dev/null; rc=$?
check "refuses at 50%" 2 "$rc"
check "command not run" no "$([ -e "$tmp/ran1" ] && echo yes || echo no)"

# 2. A reading whose window already reset counts as 0%: starts.
rollout "$tmp/s2" 95 "$past"
"$guard" -s "$tmp/s2" -- touch "$tmp/ran2" 2>/dev/null; rc=$?
check "reset window starts" 0 "$rc"
check "command ran" yes "$([ -e "$tmp/ran2" ] && echo yes || echo no)"

# 3. Below start_max: runs, passes the command's exit status through,
#    and does not count its own `codex exec` argument as another job.
rollout "$tmp/s3" 10 "$future"
"$guard" -s "$tmp/s3" -- sh -c 'exit 3' 'codex exec' 2>/dev/null; rc=$?
check "exit status passes through" 3 "$rc"

# 4. Plan crosses stop while running: the guard kills the job and exits 2.
rollout "$tmp/s4" 10 "$future"
( sleep 2; rollout "$tmp/s4" 85 "$future" ) &
start=$(date +%s)
"$guard" -s "$tmp/s4" -x 80 -- sleep 30 2>/dev/null; rc=$?
check "stops at 85%" 2 "$rc"
check "stopped early" yes "$([ $(( $(date +%s) - start )) -lt 15 ] && echo yes || echo no)"

# 5. Another codex exec running: refuses.
rollout "$tmp/s5" 10 "$future"
bash -c 'exec -a "codex exec guard-test-other" sleep 30' &
sleep 0.5
"$guard" -s "$tmp/s5" -- touch "$tmp/ran5" 2>/dev/null; rc=$?
check "refuses beside another codex exec" 2 "$rc"
check "command not run beside another" no "$([ -e "$tmp/ran5" ] && echo yes || echo no)"

exit $fail
