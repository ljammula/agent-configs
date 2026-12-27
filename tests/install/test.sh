#!/usr/bin/env bash
# Offline tests for install.sh's options, on a copy of this repo and throwaway homes.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
failed=0
ok() { if "${@:2}"; then echo "ok $1"; else echo "FAIL $1"; failed=1; fi; }

C="$T/code/agent-configs"
mkdir -p "$C"
(cd "$ROOT" && tar cf - install.sh claude codex copilot pi work) | (cd "$C" && tar xf -)
git init -q "$C"
# install <home> <args...>: no claude on PATH, so the plugin step stays out.
install() { HOME="$T/$1" PATH=/usr/bin:/bin /bin/bash "$C/install.sh" "${@:2}" >"$T/$1.log" 2>&1; }
target() { readlink "$T/$1" 2>/dev/null; }

install none; code=$?
ok "pi without its sibling repo fails" test "$code" = 1
# macOS' /usr/bin/python3 writes a cache under ~/Library, so the home itself may exist.
ok "and changes nothing" test ! -e "$T/none/.claude" -a ! -e "$T/none/.codex" -a ! -e "$T/none/.copilot" -a ! -e "$T/none/.pi"

install some --agents claude,codex,copilot
ok "leaving pi out installs the rest" test $? = 0
ok "codex gets the gate" test "$(target some/.codex/hooks.json)" = "$C/codex/hooks.json"
ok "copilot gets the gate" test "$(target some/.copilot/hooks/agent-configs.json)" = "$C/copilot/hooks.json"
ok "codex gets the shared skills" test "$(target some/.codex/skills/grilling)" = "$C/claude/skills/grilling"
ok "pi is left alone" test ! -e "$T/some/.pi"

mkdir -p "$T/code/pi-harness-hardening/skills" "$T/code/pi-harness-hardening/extensions"
git -C "$C" config --unset agent-configs.agents
install me
ok "all four install" test $? = 0
ok "pi gets the gate" test "$(target me/.pi/agent/extensions/publish-gate.ts)" = "$C/pi/extensions/publish-gate.ts"
ok "personal instructions" test "$(target me/.claude/CLAUDE.md)" = "$C/claude/CLAUDE.md"

install me --agents copilot,pi --profile work
ok "switching to work" test $? = 0
ok "work instructions" test "$(target me/.copilot/copilot-instructions.md)" = "$C/work/copilot.md"
ok "pi work instructions" test "$(target me/.pi/agent/AGENTS.md)" = "$C/work/pi.md"
ok "personal Claude files are removed" test ! -e "$T/me/.claude/CLAUDE.md" -a ! -e "$T/me/.claude/settings.json"
ok "the home stack provider is removed" test ! -e "$T/me/.pi/agent/extensions/ai-stack-local.ts"

install me
ok "a plain rerun remembers work" test "$(target me/.copilot/copilot-instructions.md)" = "$C/work/copilot.md"
ok "and the agents" test ! -e "$T/me/.claude/CLAUDE.md"

mkdir -p "$T/own/.codex" && echo '{}' >"$T/own/.codex/hooks.json"
install own --agents codex --profile personal
ok "a hooks file that is not ours fails the install" test $? = 1
ok "and says so" grep -q "NOT GATED" "$T/own.log"
install own --agents codex --force
ok "--force after other options replaces it" test "$(target own/.codex/hooks.json)" = "$C/codex/hooks.json"

for list in "claude codex" "claude, codex" "" "claude,"; do
  install me --agents="$list"
  code=$?
  # An empty value falls back to the remembered list; the others are refused.
  [[ -n "$list" ]] && ok "bad agent list refused: '$list'" test "$code" = 2
done

install me --profile nonsense
ok "an unknown profile is refused" test $? = 2

exit "$failed"
