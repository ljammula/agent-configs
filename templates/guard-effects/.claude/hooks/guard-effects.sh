#!/bin/bash
# PreToolUse hook (Bash): block commands with effects outside this machine. Exit 2 blocks the call and shows
# stderr to the agent. Local work (builds, tests, calls to a server on localhost) is untouched.
#
# Blocked: pushing or publishing (git push, gh writes, npm/yarn publish, docker push), piping a download into a
# shell, remote shells and copies (ssh, scp, rsync to host:path), and HTTP writes (curl/wget sending data or a
# non-GET method) to any host other than localhost.

input=$(cat)
if command -v jq >/dev/null 2>&1; then
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
else
  cmd=$(node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);process.stdout.write((j.tool_input&&j.tool_input.command)||"")}catch(e){process.stdout.write("")}})' <<<"$input")
fi
[ -n "$cmd" ] || exit 0

block() {
  echo "Blocked by guard-effects: $1. This repo's agents do not act outside this machine; leave it to a person and say so in your summary." >&2
  exit 2
}

# A command name starts after anything that cannot be part of a name: a space, quote, slash (/usr/bin/git),
# parenthesis or the start of a segment, so `bash -c 'git push'` and absolute paths are caught too.
B='(^|[^[:alnum:]_.-])'

# Split on shell separators so each simple command is checked on its own.
segments=$(sed -E 's/(\|\||&&|;|\|)/\n&\n/g' <<<"$cmd")

grep -qE "${B}git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*[[:space:]]+push([[:space:]'\"]|\$)" <<<"$segments" && block "git push"
grep -qE "${B}"'gh[[:space:]]+(pr[[:space:]]+(create|merge|close|comment|review|edit)|release|repo[[:space:]]+(create|delete|edit)|issue[[:space:]]+(create|comment|close|edit)|api[[:space:]].*(-X|--method)[[:space:]]*(POST|PUT|PATCH|DELETE))' <<<"$cmd" && block "GitHub write"
grep -qE "${B}(npm|yarn|pnpm)[[:space:]]+publish|${B}docker[[:space:]]+push|${B}twine[[:space:]]+upload" <<<"$cmd" && block "publishing a package or image"
grep -qE '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$)' <<<"$cmd" && block "piping a download into a shell"
grep -qE "${B}(ssh|scp|sftp)[[:space:]]" <<<"$cmd" && block "remote shell or copy"
grep -qE "${B}rsync[[:space:]].*[[:alnum:]_.-]+:" <<<"$cmd" && block "rsync to a remote host"

while IFS= read -r seg; do
  grep -qE "${B}(curl|wget)[[:space:]]" <<<"$seg" || continue
  grep -qE '[[:space:]](-d|--data[a-z-]*|-F|--form|-T|--upload-file|--post-data|--post-file|--body-data)([[:space:]=]|$)|(-X|--request|--method)[[:space:]=]*["'\'']?(POST|PUT|PATCH|DELETE)' <<<"$seg" || continue
  hosts=$(grep -oE 'https?://[^/[:space:]"'\'':]+' <<<"$seg" | sed -E 's|https?://||')
  [ -n "$hosts" ] || block "an HTTP write with no visible host"
  while IFS= read -r h; do
    case "$h" in
      localhost | 127.0.0.1 | '[::1]') ;;
      *) block "an HTTP write to $h" ;;
    esac
  done <<<"$hosts"
done <<<"$segments"

exit 0
