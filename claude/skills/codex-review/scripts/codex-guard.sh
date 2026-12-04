#!/bin/bash
# codex-guard.sh [-s sessions_dir] [-m start_max] [-x stop] -- command [args...]
#
# Runs a Codex job only while the shared ChatGPT plan has room, and stops it
# when the plan's 5-hour window fills:
#   - refuses to start when another `codex exec` is running;
#   - refuses to start when the newest rollout reads start_max% or more
#     (a reading whose window has already reset counts as 0%);
#   - starts the command, reads the newest rollout every GUARD_INTERVAL
#     seconds, and kills the command at stop% or more.
# Exit: the command's own status; 2 when the guard stopped or refused it.
# Defaults: sessions ~/.codex/sessions, start_max 40, stop 80.
set -u

sessions="$HOME/.codex/sessions"
start_max=40
stop=80
interval="${GUARD_INTERVAL:-30}"

while getopts 's:m:x:' opt; do
  case $opt in
    s) sessions=$OPTARG ;;
    m) start_max=$OPTARG ;;
    x) stop=$OPTARG ;;
    *) echo "usage: $0 [-s sessions_dir] [-m start_max] [-x stop] -- command [args...]" >&2; exit 64 ;;
  esac
done
shift $((OPTIND - 1))
[ "${1:-}" = "--" ] && shift
[ $# -gt 0 ] || { echo "codex-guard: no command given" >&2; exit 64; }

# used_percent of the newest rollout's primary window; empty when unknown.
plan_used() {
  local f
  f=$(find "$sessions" -name 'rollout-*.jsonl' -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -1)
  [ -n "$f" ] || return 0
  python3 -I - "$f" <<'PY'
import json, sys, time
used = resets = None
for line in open(sys.argv[1], errors="ignore"):
    if '"primary"' not in line:
        continue
    try:
        stack = [json.loads(line)]
    except ValueError:
        continue
    while stack:
        x = stack.pop()
        if isinstance(x, dict):
            p = x.get("primary")
            if isinstance(p, dict) and "used_percent" in p:
                used, resets = p["used_percent"], p.get("resets_at")
            stack.extend(x.values())
        elif isinstance(x, list):
            stack.extend(x)
if used is not None:
    print(0 if isinstance(resets, (int, float)) and resets < time.time() else int(used))
PY
}

# This guard's own command line names `codex exec`; skip its pid (macOS
# pgrep already leaves out its ancestors, Linux pgrep does not).
if pgrep -f 'codex exec' | grep -vqx "$$"; then
  echo "codex-guard: another codex exec is running; not starting" >&2
  exit 2
fi
used=$(plan_used)
echo "codex-guard: plan ${used:-unknown}% used before start (start below $start_max%, stop at $stop%)" >&2
if [ -n "$used" ] && [ "$used" -ge "$start_max" ]; then
  echo "codex-guard: plan at $used%, not starting" >&2
  exit 2
fi

"$@" &
child=$!
while kill -0 "$child" 2>/dev/null; do
  sleep "$interval"
  used=$(plan_used)
  if [ -n "$used" ] && [ "$used" -ge "$stop" ]; then
    echo "codex-guard: plan at $used%, stopping the job" >&2
    pkill -P "$child" 2>/dev/null
    kill "$child" 2>/dev/null
    wait "$child" 2>/dev/null
    exit 2
  fi
done
wait "$child"
