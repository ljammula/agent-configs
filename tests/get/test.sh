#!/usr/bin/env bash
# Offline tests for get.sh: GitHub is redirected to bare repos, and the hook check is a stand-in.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_GLOBAL="$T/gitconfig"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t.invalid
git config --global url."file://$T/remote/".insteadOf "https://github.com/ljammula/"
git config --global init.defaultBranch main
failed=0
ok() { if "${@:2}"; then echo "ok $1"; else echo "FAIL $1"; failed=1; fi; }

# The two "GitHub" repos: this checkout's installer, and a stand-in pi repo.
mkdir -p "$T/src/agent-configs" "$T/src/pi-harness-hardening/skills" "$T/src/pi-harness-hardening/extensions"
(cd "$ROOT" && cp -R get.sh install.sh claude codex copilot pi work "$T/src/agent-configs/")
mkdir -p "$T/src/agent-configs/scripts"
echo 'import os; open(os.path.expanduser("~/checked"), "a").write("x")' >"$T/src/agent-configs/scripts/check-hooks.py"
: >"$T/src/pi-harness-hardening/skills/keep" && : >"$T/src/pi-harness-hardening/extensions/keep"
publish() { git -C "$T/src/$1" add -A && git -C "$T/src/$1" commit -qm c && git -C "$T/src/$1" push -q "$T/remote/$1.git" HEAD:main; }
for repo in agent-configs pi-harness-hardening; do
  git init -q --bare "$T/remote/$repo.git" && git init -q "$T/src/$repo" && publish "$repo"
done

# get <home> <args...>, as piped from curl.
get() { HOME="$T/$1" PATH=/usr/bin:/bin /bin/bash -s -- "${@:2}" <"$ROOT/get.sh" >"$T/$1.log" 2>&1; }

get me
ok "a fresh machine installs" test $? = 0
ok "clones both repos" test -d "$T/me/code/agent-configs/.git" -a -d "$T/me/code/pi-harness-hardening/.git"
ok "links the gate" test -L "$T/me/.codex/hooks.json"
ok "and checks the hooks" test -f "$T/me/checked"

echo new >"$T/src/agent-configs/claude/new-file" && publish agent-configs
echo mine >"$T/me/code/agent-configs/untracked"
get me
ok "a rerun updates" test $? = 0 -a -f "$T/me/code/agent-configs/claude/new-file"
ok "and keeps local files" test -f "$T/me/code/agent-configs/untracked"

echo theirs >"$T/src/agent-configs/untracked" && publish agent-configs
get me
ok "a change in the way stops the update" test $? = 1
ok "without overwriting it" grep -q mine "$T/me/code/agent-configs/untracked"
rm "$T/me/code/agent-configs/untracked"

git -C "$T/me/code/agent-configs" switch -q -c side
get me
ok "a checkout off main is left alone" test $? = 1
ok "and says why" grep -q "not main" "$T/me.log"

get work --agents copilot --profile work
ok "options pass through" test $? = 0 -a "$(readlink "$T/work/.copilot/copilot-instructions.md")" = "$T/work/code/agent-configs/work/copilot.md"
ok "without pi, its repo is not fetched" test ! -e "$T/work/code/pi-harness-hardening"
get work
ok "a plain rerun remembers that" test $? = 0 -a ! -e "$T/work/code/pi-harness-hardening"

mv "$T/remote/pi-harness-hardening.git" "$T/hidden.git"
get locked
ok "no access to the pi repo stops" test $? = 1
ok "says it is the private repo and how to go on" grep -q "Pi needs the private repo" "$T/locked.log"
ok "and installs nothing" test ! -e "$T/locked/.claude" -a ! -e "$T/locked/.codex"

mkdir -p "$T/empty/code/agent-configs" && echo keep >"$T/empty/code/agent-configs/file"
get empty
ok "a folder that is not a clone is left alone" test $? = 1 -a -f "$T/empty/code/agent-configs/file" -a ! -e "$T/empty/.claude"

mkdir -p "$T/mine/.claude" && echo '{}' >"$T/mine/.claude/settings.json"
get mine
ok "an agent's own hook settings are reported, not replaced" test $? = 1 -a ! -L "$T/mine/.claude/settings.json" -a ! -e "$T/mine/checked"

exit "$failed"
