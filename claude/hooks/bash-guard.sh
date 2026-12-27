#!/bin/bash
# PreToolUse hook (Bash): block two command shapes that silently corrupt work.
# Exit 2 blocks the call. Claude and Codex show stderr, Copilot shows the JSON.
#
# 1. Backticks in inline commit/PR text (`git commit -m "..."`, `gh pr create
#    --body "..."`): bash runs each backtick span as command substitution, so the
#    text is mangled with no error (seen 2026-09-11). A quoted heredoc
#    (<<'EOF') is safe and allowed.
# 2. run_in_background:true plus a trailing `&`: the tool reports "completed" at
#    once while the real process runs untracked (orphaned Temporal workflow and
#    containers, 2026-09-14).

# deny <reason without quotes or backslashes>
deny() {
  echo "$1" >&2
  printf '{"permissionDecision":"deny","permissionDecisionReason":"%s"}\n' "$1"
  exit 2
}

# Python, not jq: the publish gate already needs it, and a missing tool must block.
if ! parsed=$(python3 -c 'import json, sys
call = json.load(sys.stdin).get("tool_input") or {}
print("true" if call.get("run_in_background") else "false")
print(call.get("command") or "")'); then
  deny "Blocked: bash-guard could not read the hook input (is python3 installed?)."
fi
bg=${parsed%%$'\n'*}
cmd=${parsed#*$'\n'}
[[ "$parsed" == *$'\n'* ]] && [ -n "$cmd" ] || exit 0

inline_text='(git commit|gh (pr|issue) (create|comment|review|edit)).*(-[a-zA-Z]*m|--message|--body|-b)[ =]'
if [[ "$cmd" == *'`'* ]] && grep -qE "$inline_text" <<<"$cmd" &&
  ! grep -qE "<<-?[[:space:]]*['\"]" <<<"$cmd"; then
  deny "Blocked: backticks in inline commit/PR text run as command substitution. Write the text to a file and use 'git commit -F <file>' or 'gh ... --body-file <file>'."
fi

if [[ "$bg" == "true" ]] && grep -qE '(^|[^&])&[[:space:]]*$' <<<"$cmd"; then
  deny "Blocked: run_in_background already detaches the command. Drop the trailing '&' so the tool tracks the real process."
fi

exit 0
