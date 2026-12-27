#!/usr/bin/env bash
# Offline tests for claude/hooks/bash-guard.sh.
set -uo pipefail
HOOK="$(cd "$(dirname "$0")/../.." && pwd)/claude/hooks/bash-guard.sh"
failed=0

# expect <name> <exit code> <hook input>
expect() {
  local got
  bash "$HOOK" <<<"$3" >/dev/null 2>&1
  got=$?
  if [ "$got" = "$2" ]; then echo "ok $1"; else echo "FAIL $1: exit $got, want $2"; failed=1; fi
}

expect "backticks in a commit message" 2 '{"tool_input":{"command":"git commit -m \"a `b`\""}}'
expect "quoted heredoc is safe" 0 '{"tool_input":{"command":"gh pr create --body \"$(cat <<'"'"'E'"'"'\n`b`\nE\n)\""}}'
expect "a command on a later line" 2 '{"tool_input":{"command":"cd x\ngit commit -m \"a `b`\""}}'
expect "background with a trailing &" 2 '{"tool_input":{"command":"sleep 9 &","run_in_background":true}}'
expect "plain command" 0 '{"tool_input":{"command":"ls"}}'
expect "no command" 0 '{"tool_input":{}}'
expect "unreadable input blocks" 2 'not json'

exit "$failed"
