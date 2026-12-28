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

# git that fails instead of waiting for a password. If git's own saved sign-in does not work (none,
# or another account's), try again with gh's.
quiet_git() {
  GIT_TERMINAL_PROMPT=0 git "$@" && return 0
  command -v gh >/dev/null 2>&1 || return 1
  GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c 'credential.helper=!gh auth git-credential' "$@"
}

# fetch <repo>: clone it into ~/code, or fast-forward its main. Callers use `fetch ... ||`, which
# turns `set -e` off in here, so every step says what happens when it fails.
fetch() {
  local dir="$HOME/code/$1" branch
  if [[ ! -e "$dir/.git" ]]; then
    quiet_git clone -q "https://github.com/ljammula/$1.git" "$dir" || return 1
    echo "cloned $dir"
    return 0
  fi
  branch="$(git -C "$dir" branch --show-current)" || return 1
  [[ "$branch" == main ]] || stop "$dir is on '${branch:-no branch}', not main. Switch it to main and rerun."
  # Refused by git, with everything left in place, if local changes or commits are in the way.
  quiet_git -C "$dir" pull -q --ff-only || stop "Could not update $dir. Nothing was discarded; see git's message above."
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
  git --version >/dev/null 2>&1 || stop "git is needed (macOS: xcode-select --install)."
  mkdir -p "$HOME/code"
  fetch agent-configs || stop "Could not clone agent-configs into ~/code; see git's message above."
  if wants_pi "$@"; then
    fetch pi-harness-hardening || stop "Pi needs the private repo ljammula/pi-harness-hardening. Sign in with
'gh auth login' (or 'gh auth switch') as ljammula and rerun, or leave Pi out: ... | bash -s -- --agents claude,codex,copilot"
  fi
  "$HOME/code/agent-configs/install.sh" "$@" </dev/null
  echo "Checking that the hooks run..."
  python3 "$HOME/code/agent-configs/scripts/check-hooks.py" </dev/null ||
    stop "Installed, but not every hook is proven: see the lines above, fix, and rerun the same command."
}

# On one line, so bash has read all of it before anything can touch stdin.
main "$@"; exit
