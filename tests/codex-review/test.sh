#!/usr/bin/env bash
# Tests for claude/skills/codex-review/scripts/{plan-usage.py,codex-guard.sh}.
set -uo pipefail

scripts="$(cd "$(dirname "$0")/../.." && pwd)/claude/skills/codex-review/scripts"
guard="$scripts/codex-guard.sh"
reader="$scripts/plan-usage.py"
tmp="$(mktemp -d)"
trap 'pkill -f "codex exec guard-test-other" 2>/dev/null; rm -rf "$tmp"' EXIT
export GUARD_INTERVAL=1 PLAN_USAGE_TIMEOUT=3
fail=0

check() {
  local name=$1 want=$2 got=$3
  if [ "$got" != "$want" ]; then echo "FAIL $name: want $want, got $got" >&2; fail=1; else echo "ok $name"; fi
}

future=$(( $(date +%s) + 3600 ))
past=$(( $(date +%s) - 60 ))

# --- plan-usage.py against a fake `codex app-server` that answers from $FAKE_RESULT ---
mkdir -p "$tmp/bin"
cat > "$tmp/bin/codex" <<'FAKE'
#!/usr/bin/env python3
import json, os, sys
while True:
    line = sys.stdin.readline()  # line by line: iteration would wait for a full buffer
    if not line:
        break
    msg = json.loads(line)
    if msg.get("id") == 2 and os.environ.get("FAKE_RESULT") != "silent":
        print(json.dumps({"id": 2, "result": json.loads(os.environ["FAKE_RESULT"])}), flush=True)
FAKE
chmod +x "$tmp/bin/codex"

usage() {  # usage <result json> -> "<stdout>/<exit>"
  local out rc
  out=$(FAKE_RESULT="$1" PATH="$tmp/bin:$PATH" python3 -I "$reader"); rc=$?
  echo "$out/$rc"
}
r_used=$(printf '{"ordinaryUsageAllowed":true,"rateLimits":{"primary":{"usedPercent":37,"resetsAt":%s}}}' "$future")
r_limit=$(printf '{"ordinaryUsageAllowed":false,"rateLimits":{"primary":{"usedPercent":12,"resetsAt":%s}}}' "$future")
r_reset=$(printf '{"rateLimits":{"primary":{"usedPercent":95,"resetsAt":%s}}}' "$past")
check "reader: used percent" "37/0" "$(usage "$r_used")"
check "reader: limit reached reads 100" "100/0" "$(usage "$r_limit")"
check "reader: reset window reads 0" "0/0" "$(usage "$r_reset")"
check "reader: no primary is unknown" "/1" "$(usage '{"rateLimits":{"primary":null}}')"
check "reader: no answer is unknown" "/1" "$(usage silent)"
out=$(PATH="/usr/bin:/bin" python3 -I "$reader"); rc=$?
check "reader: no codex is unknown" "/1" "$out/$rc"

# --- codex-guard.sh with a reader that prints the file $tmp/usage ---
export PLAN_USAGE="cat $tmp/usage"

# 1. At or above start_max: refuses, command never runs.
echo 50 > "$tmp/usage"
"$guard" -m 40 -x 80 -- touch "$tmp/ran1" 2>/dev/null; rc=$?
check "guard: refuses at 50%" 2 "$rc"
check "guard: command not run" no "$([ -e "$tmp/ran1" ] && echo yes || echo no)"

# 2. Unreadable usage: refuses to start.
: > "$tmp/usage"
"$guard" -- touch "$tmp/ran2" 2>/dev/null; rc=$?
check "guard: refuses when unreadable" 2 "$rc"
check "guard: command not run when unreadable" no "$([ -e "$tmp/ran2" ] && echo yes || echo no)"

# 3. Below start_max: runs, passes the command's exit status through,
#    and does not count its own `codex exec` argument as another job.
echo 10 > "$tmp/usage"
"$guard" -- sh -c 'exit 3' 'codex exec' 2>/dev/null; rc=$?
check "guard: exit status passes through" 3 "$rc"

# 3b. The command reads the guard's stdin (`codex exec -` takes its prompt there); a background job would get /dev/null.
echo 10 > "$tmp/usage"
got=$(echo "the prompt" | "$guard" -- cat 2>/dev/null)
check "guard: stdin reaches the command" "the prompt" "$got"

# 4. Plan crosses stop while running: the guard kills the job and exits 2.
echo 10 > "$tmp/usage"
( sleep 2; echo 85 > "$tmp/usage" ) &
start=$(date +%s)
"$guard" -x 80 -- sleep 30 2>/dev/null; rc=$?
check "guard: stops at 85%" 2 "$rc"
check "guard: stopped early" yes "$([ $(( $(date +%s) - start )) -lt 15 ] && echo yes || echo no)"

# 5. Another codex exec running: refuses.
echo 10 > "$tmp/usage"
bash -c 'exec -a "codex exec guard-test-other" sleep 30' &
sleep 0.5
"$guard" -- touch "$tmp/ran5" 2>/dev/null; rc=$?
check "guard: refuses beside another codex exec" 2 "$rc"
check "guard: command not run beside another" no "$([ -e "$tmp/ran5" ] && echo yes || echo no)"

exit $fail
