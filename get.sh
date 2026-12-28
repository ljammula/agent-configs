#!/bin/bash
# Installs or updates these configs on a macOS or Linux machine with one command:
#   curl -fsSL https://raw.githubusercontent.com/ljammula/agent-configs/main/get.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/ljammula/agent-configs/main/get.sh | bash -s -- --agents copilot,pi --profile work
# Options are install.sh's. Rerunning updates; local changes are never discarded.
set -euo pipefail

stop() {
  echo "$1" >&2
  exit 1
}

# Answers git with ljammula's gh sign-in, even when another gh account is the active one.
LJAMMULA_GH='!f() { test "$1" = get || return 0; t="$(gh auth token --hostname github.com --user ljammula 2>/dev/null)" || return 0; echo username=ljammula; echo "password=$t"; }; f'

# git that fails instead of asking for a password. If git's own saved sign-in does not work (none,
# or another account's), try again with gh's. The gh tokens are only ever offered to github.com.
quiet_git() {
  local -x GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="" GCM_INTERACTIVE=never
  # An SSH machine that does not answer, or a stalled transfer, fails; slow progress is fine. An HTTPS
  # connect still waits for the system's own limit, but is only tried once.
  local -x GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME=60
  [[ -z "${SSH_COMMAND:-}" ]] ||
    local -x GIT_SSH_COMMAND="$SSH_COMMAND -o BatchMode=yes -o ConnectTimeout=15 -o ServerAliveInterval=15"
  local helper first
  first="$(git "$@" 2>&1)" && return 0
  # Another sign-in does not help with SSH, or with a server that does not answer.
  case "$first" in
    *"Could not read from remote repository"* | *"timed out"* | *"too slow"* | \
    *"Failed to connect"* | *"Couldn't connect"* | *"connection timeout"* | *"Could not resolve"*) printf '%s\n' "$first" >&2; return 1 ;;
  esac
  if command -v gh >/dev/null 2>&1; then
    for helper in "$LJAMMULA_GH" '!gh auth git-credential'; do
      git -c credential.helper= -c "credential.https://github.com.helper=$helper" "$@" >/dev/null 2>&1 && return 0
    done
  fi
  printf '%s\n' "$first" >&2
  return 1
}

# Both checkouts are looked at before either is touched.
on_main() {
  local dir="$HOME/code/$1" branch
  [[ -e "$dir/.git" ]] || return 0
  branch="$(git -C "$dir" branch --show-current)" || stop "git cannot read $dir."
  [[ "$branch" == main ]] || stop "$dir is on '${branch:-no branch}', not main. Switch it to main and rerun."
}

# fetch <repo>: clone it into ~/code, or fast-forward its main. Callers use `fetch ... ||`, which
# turns `set -e` off in here, so every step says what happens when it fails.
fetch() {
  local dir="$HOME/code/$1"
  local SSH_COMMAND=""
  if [[ ! -e "$dir/.git" ]]; then
    quiet_git clone -q "https://github.com/ljammula/$1.git" "$dir" || return 1
    echo "cloned $dir"
    return 0
  fi
  # GIT_SSH_COMMAND, set in quiet_git, hides core.sshCommand and GIT_SSH, so carry them over. Only
  # for a checkout: before a clone, git cannot say what a per-folder include would set.
  SSH_COMMAND="${GIT_SSH_COMMAND:-$(git -C "$dir" config core.sshCommand || printf '%q' "${GIT_SSH:-ssh}")}"
  # Refused by git, with everything left in place, if local changes or commits are in the way.
  # Autostash is off: it would put conflict markers into files the agents are reading.
  quiet_git -C "$dir" -c merge.autostash=false -c rebase.autostash=false pull -q --ff-only --no-rebase ||
    stop "Could not update $dir from its remote '$(git -C "$dir" config branch.main.remote || true)'. Nothing was discarded; see git's message above."
  echo "updated $dir"
}

# Pi is installed unless --agents (now, or remembered by an earlier install) leaves it out.
wants_pi() {
  local agents=""
  while (($#)); do
    case "$1" in
      --agents) agents="${2:-}" ;;
      --agents=*) agents="${1#*=}" ;;
    esac
    shift
  done
  agents="${agents:-$(git -C "$HOME/code/agent-configs" config --local --get agent-configs.agents 2>/dev/null || true)}"
  [[ -z "$agents" || ",$agents," == *",pi,"* ]]
}

main() {
  local pi="" unproven="" skipped=""
  git --version >/dev/null 2>&1 || stop "git is needed (macOS: xcode-select --install)."
  if wants_pi "$@"; then pi=1; fi
  mkdir -p "$HOME/code"
  on_main agent-configs
  [[ -z "$pi" ]] || on_main pi-harness-hardening
  fetch agent-configs || stop "Could not clone agent-configs into ~/code; see git's message above."
  if [[ -n "$pi" ]]; then
    fetch pi-harness-hardening || stop "Pi needs the private repo ljammula/pi-harness-hardening. Sign in with
'gh auth login' as ljammula and rerun, or leave Pi out: ... | bash -s -- --agents claude,codex,copilot"
  fi

  LOG="$(mktemp)"
  trap 'rm -f "$LOG"' EXIT
  "$HOME/code/agent-configs/install.sh" "$@" </dev/null 2>&1 | tee "$LOG"
  echo "Checking that the hooks run..."
  python3 "$HOME/code/agent-configs/scripts/check-hooks.py" </dev/null || unproven=1
  skipped="$(sed -n 's/^skip (exists[^)]*): /  /p' "$LOG")"
  if [[ -n "$skipped" ]]; then
    printf 'Left as they were, because they are not this repo'\''s:\n%s\n' "$skipped" >&2
    echo "Move them aside and rerun, or rerun with --force, which deletes them." >&2
  fi
  [[ -z "$unproven" ]] ||
    stop "Installed, but not every hook is proven: see the lines above, fix, and rerun the same command."
  [[ -z "$skipped" ]] || stop "Installed, but this machine does not match yet: see the files above."
}

# On one line, so bash has read all of it before anything can touch stdin.
main "$@"; exit
