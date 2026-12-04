# codex-guard.sh [-m start_max] [-x stop] -- command [args...]
#
# Runs a Codex job only while the shared ChatGPT plan has room, and stops it
# when the plan's 5-hour window fills. The reading comes from plan-usage.py
# (the Codex app server's rate limits; costs no usage):
#   - refuses to start when another `codex exec` is running;
#   - refuses to start when the plan reads start_max% or more, when it says
#     usage is not allowed (read as 100%), or when it cannot be read;
#   - starts the command, reads the plan every GUARD_INTERVAL seconds, and
#     kills the command at stop% or more (an unreadable reading is logged).
# Exit: the command's own status; 2 when the guard stopped or refused it.
# Defaults: start_max 40, stop 80. PLAN_USAGE overrides the reader (tests).
set -u

here=$(cd "$(dirname "$0")" && pwd)
reader="${PLAN_USAGE:-python3 -I $here/plan-usage.py}"
start_max=40
stop=80
interval="${GUARD_INTERVAL:-30}"

while getopts 'm:x:' opt; do
  case $opt in
    m) start_max=$OPTARG ;;
    x) stop=$OPTARG ;;
    *) echo "usage: $0 [-m start_max] [-x stop] -- command [args...]" >&2; exit 64 ;;
  esac
done
shift $((OPTIND - 1))
[ "${1:-}" = "--" ] && shift
[ $# -gt 0 ] || { echo "codex-guard: no command given" >&2; exit 64; }

# The plan's 5-hour usage in percent; empty when it cannot be read.
plan_used() {
  $reader 2>/dev/null
}

# This guard's own command line names `codex exec`; skip its pid (macOS
# pgrep already leaves out its ancestors, Linux pgrep does not).
if pgrep -f 'codex exec' | grep -vqx "$$"; then
  echo "codex-guard: another codex exec is running; not starting" >&2
  exit 2
fi
used=$(plan_used)
echo "codex-guard: plan ${used:-unknown}% used before start (start below $start_max%, stop at $stop%)" >&2
if [ -z "$used" ]; then
  echo "codex-guard: cannot read the plan's usage; not starting" >&2
  exit 2
fi
if [ "$used" -ge "$start_max" ]; then
  echo "codex-guard: plan at $used%, not starting" >&2
  exit 2
fi

# A background job in a non-interactive shell gets /dev/null as stdin; keep the guard's own stdin
# (`codex exec -` reads its prompt there) by passing it on fd 3.
exec 3<&0
"$@" <&3 3<&- &
child=$!
exec 3<&-
while kill -0 "$child" 2>/dev/null; do
  sleep "$interval"
  used=$(plan_used)
  [ -n "$used" ] || echo "codex-guard: $(date +%H:%M:%S) plan usage unreadable" >&2
  if [ -n "$used" ] && [ "$used" -ge "$stop" ]; then
    echo "codex-guard: plan at $used%, stopping the job" >&2
    pkill -P "$child" 2>/dev/null
    kill "$child" 2>/dev/null
    wait "$child" 2>/dev/null
    exit 2
  fi
done
wait "$child"
