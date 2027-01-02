#!/usr/bin/env bash
# Offline tests for get.sh: GitHub is redirected to bare repos, and the hook check is a stand-in.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="$(mktemp -d)" || exit 1
T="$(cd "$T" && pwd -P)" || exit 1  # macOS temp folders are behind a symlink, which gitdir: includes do not match
unset GIT_SSH GIT_SSH_COMMAND
server=""
trap 'kill $server 2>/dev/null; rm -rf "$T"' EXIT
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
mv "$T/hidden.git" "$T/remote/pi-harness-hardening.git"

mkdir -p "$T/empty/code/agent-configs" && echo keep >"$T/empty/code/agent-configs/file"
get empty
ok "a folder that is not a clone is left alone" test $? = 1 -a -f "$T/empty/code/agent-configs/file" -a ! -e "$T/empty/.claude"

mkdir -p "$T/mine/.claude" && echo '{}' >"$T/mine/.claude/settings.json"
get mine
ok "an agent's own hook settings are reported, not replaced" test $? = 1 -a ! -L "$T/mine/.claude/settings.json" -a ! -e "$T/mine/checked"

mkdir -p "$T/kept/.copilot" && echo mine >"$T/kept/.copilot/copilot-instructions.md"
get kept --agents copilot
ok "a skipped instructions file is not success" test $? = 1 -a -f "$T/kept/checked"
ok "and is named at the end" grep -q "does not match yet" "$T/kept.log"
ok "and is kept" grep -q mine "$T/kept/.copilot/copilot-instructions.md"

# Autostash, however it is configured, must not merge a local edit into an incoming change.
git config --global merge.autostash true
git config --global rebase.autostash true
git config --global pull.rebase true
get stash --agents copilot
echo local >"$T/stash/code/agent-configs/claude/new-file"
echo upstream >"$T/src/agent-configs/claude/new-file" && publish agent-configs
get stash
ok "with autostash on, a conflicting edit stops the update" test $? = 1
ok "and is left exactly as it was" test "$(cat "$T/stash/code/agent-configs/claude/new-file")" = local
git config --global --unset merge.autostash
git config --global --unset rebase.autostash
git config --global --unset pull.rebase

# pi checkout on another branch: nothing is updated, not even agent-configs.
get both
git -C "$T/both/code/pi-harness-hardening" switch -q -c side
before="$(git -C "$T/both/code/agent-configs" rev-parse HEAD)"
echo more >"$T/src/agent-configs/claude/more" && publish agent-configs
get both
ok "one checkout off main updates neither" test $? = 1 -a "$(git -C "$T/both/code/agent-configs" rev-parse HEAD)" = "$before"

# A checkout that tracks another machine over SSH. The stand-in ssh hangs unless told how long to wait.
get far
far="$T/far/code/pi-harness-hardening"
mkdir -p "$T/ssh-bin"
printf '#!/bin/sh\ncase "$*" in *BatchMode=yes*ConnectTimeout=*) echo "ssh: cannot reach laptop" >&2; exit 255 ;; esac\necho hung >>"%s/hung"; sleep 5; exit 255\n' "$T" >"$T/ssh-bin/ssh"
chmod +x "$T/ssh-bin/ssh"
git -C "$far" remote add laptop user@laptop.invalid:code/pi
git -C "$far" config branch.main.remote laptop
git -C "$far" config core.sshCommand "$T/ssh-bin/ssh"
get far
ok "a machine that does not answer stops the run" test $? = 1 -a ! -e "$T/hung"
ok "and the message names the checkout and its remote" grep -q "pi-harness-hardening from its remote 'laptop'" "$T/far.log"
ok "with ssh's own reason" grep -q "cannot reach laptop" "$T/far.log"

git -C "$far" config --unset core.sshCommand
mkdir -p "$T/ssh dir" && cp "$T/ssh-bin/ssh" "$T/ssh dir/ssh"
GIT_SSH="$T/ssh dir/ssh" get far
ok "GIT_SSH is carried over" grep -q "cannot reach laptop" "$T/far.log"

# Before a clone, an SSH command from a per-folder include must be left to git.
printf '#!/bin/sh\necho used >>"%s/included"; exit 255\n' "$T" >"$T/ssh-bin/work-ssh"
chmod +x "$T/ssh-bin/work-ssh"
git config -f "$T/folderconfig" core.sshCommand "$T/ssh-bin/work-ssh"
git config -f "$T/incconfig" url."user@host.invalid:".insteadOf "https://github.com/ljammula/"
git config -f "$T/incconfig" includeIf."gitdir:$T/inc/code/".path "$T/folderconfig"
GIT_CONFIG_GLOBAL="$T/incconfig" get inc
ok "a clone keeps the SSH command of its folder" test -e "$T/included"

# A server that refuses the connection is tried once, not again with each sign-in.
mkdir -p "$T/count"
printf '#!/bin/sh\ncase " $* " in *" clone "*) echo x >>"%s/tries" ;; esac\nexec /usr/bin/git "$@"\n' "$T" >"$T/count/git"
printf '#!/bin/sh\n' >"$T/count/gh"
chmod +x "$T/count/git" "$T/count/gh"
sed "s#https://github.com/#http://127.0.0.1:1/#g" "$ROOT/get.sh" |
  HOME="$T/refused" GIT_CONFIG_GLOBAL=/dev/null PATH="$T/count:/usr/bin:/bin" /bin/bash >"$T/refused.log" 2>&1
ok "a refused connection is tried once" test "$(wc -l <"$T/tries" | tr -d ' ')" = 1

# Private repos behind a password, with a stand-in gh: never ask, use gh's ljammula sign-in.
for repo in agent-configs pi-harness-hardening; do git -C "$T/remote/$repo.git" update-server-info; done
mkdir -p "$T/web" && ln -s "$T/remote" "$T/web/ljammula"
python3 - "$T/web" "$T/port" <<'PY' &
import base64, functools, http.server, sys
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        want = "Basic " + base64.b64encode(b"ljammula:good").decode()
        if self.headers.get("Authorization") != want:
            self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="t"'); self.end_headers()
            return
        super().do_GET()
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(H, directory=sys.argv[1]))
open(sys.argv[2], "w").write(str(s.server_port))
s.serve_forever()
PY
server=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s "$T/port" ]] && break; sleep 0.3; done
url="http://127.0.0.1:$(cat "$T/port")"
mkdir -p "$T/bin"
printf '#!/bin/sh\necho asked >>"%s/asked"\n' "$T" >"$T/bin/askpass"
cat >"$T/bin/gh" <<'GH'
#!/bin/sh
# Only ljammula's token is right, and ljammula is not the active account.
case "$*" in
  "auth token --hostname github.com --user ljammula") [ -n "${NO_LJ:-}" ] && exit 1; echo good ;;
  "auth git-credential get") echo username=other; echo password=bad ;;
esac
GH
chmod +x "$T/bin/askpass" "$T/bin/gh"
# The script as published, with GitHub's address swapped for the local server.
signin() {
  sed "s#https://github.com#$url#g" "$ROOT/get.sh" |
    HOME="$T/$1" PATH="$T/bin:/usr/bin:/bin" GIT_ASKPASS="$T/bin/askpass" SSH_ASKPASS="$T/bin/askpass" \
      /bin/bash >"$T/$1.log" 2>&1
}
git config --global --unset url."file://$T/remote/".insteadOf
signin lj
ok "clones with gh's ljammula sign-in when it is not the active one" test $? = 0 -a -d "$T/lj/code/pi-harness-hardening/.git"
NO_LJ=1 signin nobody
ok "without a sign-in that works, it stops" test $? = 1 -a ! -e "$T/nobody/.claude"
ok "and never asks for a password" test ! -e "$T/asked"

exit "$failed"
