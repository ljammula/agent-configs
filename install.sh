#!/bin/bash
# Symlink this repo's configs/skills/hooks into the live locations each agent
# reads from (~/.claude, ~/.codex, ~/.copilot, ~/.pi). Symlinking whole skill
# directories (not just SKILL.md) means scripts/ subdirs and future files
# stay live-synced automatically -- no separate copy step, ever.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "usage: ./install.sh [--force] [--agents claude,codex,copilot,pi] [--profile personal|work]" >&2
  exit 2
}
FORCE="" AGENTS="" PROFILE="" GIVEN_AGENTS="" GIVEN_PROFILE=""
while (($#)); do
  case "$1" in
    --force) FORCE=--force ;;
    --agents) (($# > 1)) || usage; GIVEN_AGENTS="$2"; shift ;;
    --agents=*) GIVEN_AGENTS="${1#*=}" ;;
    --profile) (($# > 1)) || usage; GIVEN_PROFILE="$2"; shift ;;
    --profile=*) GIVEN_PROFILE="${1#*=}" ;;
    *) usage ;;
  esac
  shift
done
# A choice given once is remembered in this clone, so a later plain ./install.sh
# does not put personal settings back on a work machine.
remembered() { git -C "$REPO_ROOT" config --local --get "agent-configs.$1" 2>/dev/null || true; }
AGENTS="${GIVEN_AGENTS:-$(remembered agents)}"
AGENTS="${AGENTS:-claude,codex,copilot,pi}"
PROFILE="${GIVEN_PROFILE:-$(remembered profile)}"
PROFILE="${PROFILE:-personal}"
[[ "$PROFILE" == personal || "$PROFILE" == work ]] || usage
one="(claude|codex|copilot|pi)"
[[ "$AGENTS" =~ ^$one(,$one)*$ ]] || usage
wants() { [[ ",$AGENTS," == *",$1,"* ]]; }

# Fail before changing anything: a half install would look like a whole one.
# The hook settings name /usr/bin/python3, and bash-guard takes python3 from PATH.
if ! /usr/bin/python3 -c '' >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  echo "A working /usr/bin/python3 is needed by the hooks every agent runs (macOS: xcode-select --install)." >&2
  exit 1
fi
if wants pi && [[ ! -d "$REPO_ROOT/../pi-harness-hardening/skills" || ! -d "$REPO_ROOT/../pi-harness-hardening/extensions" ]]; then
  echo "Pi needs pi-harness-hardening cloned next to this repo: $(dirname "$REPO_ROOT")/pi-harness-hardening" >&2
  echo "Clone it, or leave Pi out: ./install.sh --agents claude,codex,copilot" >&2
  exit 1
fi
[[ -z "$GIVEN_AGENTS" ]] || git -C "$REPO_ROOT" config --local agent-configs.agents "$AGENTS"
[[ -z "$GIVEN_PROFILE" ]] || git -C "$REPO_ROOT" config --local agent-configs.profile "$PROFILE"
echo "profile: $PROFILE, agents: $AGENTS"

# claude/skills is the one source of shared skills; every agent gets this list
# (and done-check).
SHARED_SKILLS=(pre-pr-review live-validation agent-brief handoff grilling grill-with-docs domain-modeling hallmark)
# Pi-only global skills: no claude/skills counterpart exists,
# so these aren't in SHARED_SKILLS (link_skills silently skips a name whose
# source dir is missing, but calling them "portable" when they're not would
# be misleading). Adapted from https://github.com/mattpocock/skills for pi's
# single-agent, no-subagent, small-context constraints -- see
# pi/skills/<name>/SKILL.md for what didn't port (code-review's parallel
# sub-agents, research's background agent).
PI_ONLY_PORTABLE_SKILLS=(tdd diagnosing-bugs resolving-merge-conflicts)
# PI_STACK_SKILLS is intentionally gone as a global link list: these used to
# ship into every session's system prompt regardless of repo (~1,790 of the
# harness's measured ~7,036-token startup tax, research/pi-harness-validation-status.md).
# stack-skill-overlay.ts now loads only the ones a repo's own evidence
# matches, same pattern as PROJECT_SKILLS below. The names stay here as the
# canonical list this script un-links on upgrade from machines still holding
# the old global symlinks.
PI_STACK_SKILLS=(go-service python-service flutter-app typescript-service postgres-change kafka-processing temporal-go gcp-deploy)
# karpathy-guidelines is not linked: the shared instructions replace it (the folder
# stays as the learn concept's source). Pi gets it from karpathy-guardrail.ts.
PI_PORTABLE_SKILLS=(docs-verify)
# reverse-engineer-anything is vendored from morluto/rea and hallmark from
# nutlope/hallmark, and grill-with-docs, grilling and domain-modeling from
# mattpocock/skills (see each UPSTREAM.md).
# Claude only: these depend on Claude's usage limits, drive the Codex CLI, or need
# rea's MCP server (registered separately with `claude mcp add`).
CLAUDE_ONLY_SKILLS=(model-routing codex-review reverse-engineer-anything)
# Skills removed from this repo (unused, or switched off). The install still
# unlinks them from machines that hold the old links. pi/skills keeps its own.
RETIRED_SKILLS=(backend-dev frontend-dev feature-dev pr-remediate release self-review testflight-cut
  docs-verify harvest-learnings project-bootstrap wiring-verify buildgate-retro buildgate-bundle
  local-search local-summarize)
PROJECT_SKILLS=(backend-dev frontend-dev feature-dev pr-remediate release self-review testflight-cut)
DISABLED_PI_EXTENSIONS=(co-change-suggest.ts continuation-nudge.ts)

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    echo "ok (already linked): $dst"
    return
  fi
  if [[ -e "$dst" || -L "$dst" ]]; then
    if [[ "$FORCE" != "--force" ]]; then
      echo "skip (exists, not linked to this repo -- rerun with --force to replace): $dst" >&2
      return
    fi
    # Remove whatever is there first. `ln -sfn` cannot replace a non-empty
    # directory -- it nests the link inside it -- so an explicit rm is the
    # only way to force-replace a real dir (or a wrong/dangling symlink).
    rm -rf "$dst"
  fi
  ln -s "$src" "$dst"
  echo "linked: $dst -> $src"
}

# A hook that was skipped means that agent can publish unchecked: say so at the end.
NOT_GATED=""
link_gate() {
  link "$1" "$2"
  [[ -L "$2" && "$(readlink "$2")" == "$1" ]] || NOT_GATED="$NOT_GATED $2"
}

# The same two hooks every agent runs, linked into that agent's own folder.
link_hooks() {
  link_gate "$REPO_ROOT/claude/hooks/bash-guard.sh" "$1/bash-guard.sh"
  link_gate "$REPO_ROOT/claude/hooks/done-gate.py" "$1/done-gate.py"
}

link_skills() {
  local source_root="$1" target_root="$2"
  shift 2
  for name in "$@"; do
    [[ -d "$source_root/$name" ]] || continue
    link "$source_root/$name" "$target_root/$name"
  done
}

unlink_managed_skills() {
  local target_root="$1" source_root="$2"
  shift 2
  for name in "$@"; do
    local target="$target_root/$name"
    if [[ -L "$target" && "$(readlink "$target")" == "$source_root/$name" ]]; then
      rm "$target"
      echo "unlinked retired skill: $target"
    fi
  done
}

unlink_stale_link() {
  local target="$1" legacy_source="$2"
  if [[ -L "$target" && "$(readlink "$target")" == "$legacy_source" ]]; then
    rm "$target"
    echo "unlinked stale link: $target"
  fi
}

# Instructions and settings differ by profile. Unlink the other profile's files
# first, for every agent, so switching to work removes the personal ones.
PERSONAL_FILES=(claude/CLAUDE.md claude/settings.json codex/AGENTS.md copilot/copilot-instructions.md pi/AGENTS.md)
WORK_FILES=(work/claude.md work/claude-settings.json work/codex.md work/copilot.md work/pi.md)
TARGETS=("$HOME/.claude/CLAUDE.md" "$HOME/.claude/settings.json" "$HOME/.codex/AGENTS.md"
  "$HOME/.copilot/copilot-instructions.md" "$HOME/.pi/agent/AGENTS.md")
if [[ "$PROFILE" == work ]]; then
  FILES=("${WORK_FILES[@]}") OTHER_FILES=("${PERSONAL_FILES[@]}")
  # The home stack provider and the personal project skills.
  PERSONAL_PI_EXTENSIONS=(ai-stack-local.ts project-skill-overlay.ts)
  for name in "${PERSONAL_PI_EXTENSIONS[@]}"; do
    unlink_stale_link "$HOME/.pi/agent/extensions/$name" "$REPO_ROOT/pi/extensions/$name"
  done
  DISABLED_PI_EXTENSIONS+=("${PERSONAL_PI_EXTENSIONS[@]}")
else
  FILES=("${PERSONAL_FILES[@]}") OTHER_FILES=("${WORK_FILES[@]}")
fi
for i in "${!TARGETS[@]}"; do
  unlink_stale_link "${TARGETS[$i]}" "$REPO_ROOT/${OTHER_FILES[$i]}"
done

# Claude Code
if wants claude; then
link "$REPO_ROOT/${FILES[0]}" "$HOME/.claude/CLAUDE.md"
link_gate "$REPO_ROOT/${FILES[1]}" "$HOME/.claude/settings.json"
link_hooks "$HOME/.claude/hooks"
unlink_stale_link "$HOME/.claude/RTK.md" "$REPO_ROOT/claude/RTK.md"
link "$REPO_ROOT/claude/agents/Explore.md" "$HOME/.claude/agents/Explore.md"
unlink_stale_link "$HOME/.claude/hooks/rtk-rewrite.sh" "$REPO_ROOT/claude/hooks/rtk-rewrite.sh"
link "$REPO_ROOT/claude/hooks/format-on-edit.sh" "$HOME/.claude/hooks/format-on-edit.sh"
link "$REPO_ROOT/claude/hooks/complexity-on-edit.sh" "$HOME/.claude/hooks/complexity-on-edit.sh"
link "$REPO_ROOT/claude/hooks/usage-check.sh" "$HOME/.claude/hooks/usage-check.sh"
link "$REPO_ROOT/claude/hooks/agent-needs-model.sh" "$HOME/.claude/hooks/agent-needs-model.sh"
unlink_managed_skills "$HOME/.claude/skills" "$REPO_ROOT/claude/skills" "${RETIRED_SKILLS[@]}" karpathy-guidelines
link_skills "$REPO_ROOT/claude/skills" "$HOME/.claude/skills" "${SHARED_SKILLS[@]}" "${CLAUDE_ONLY_SKILLS[@]}"
unlink_stale_link "$HOME/.claude/skills/wiring-verify" "$REPO_ROOT/claude/skills/wiring-verify"
# before-done was linked through pi/skills into pi-harness-hardening; Claude and
# Codex now use their own copy in claude/skills.
unlink_stale_link "$HOME/.claude/skills/before-done" "$REPO_ROOT/pi/skills/before-done"
# Linked as done-check: a personal skill named before-done would replace each
# repository's own before-done. The source folder keeps its name because the
# learn/ concept is stamped with that path.
unlink_stale_link "$HOME/.claude/skills/before-done" "$REPO_ROOT/claude/skills/before-done"
link "$REPO_ROOT/claude/skills/before-done" "$HOME/.claude/skills/done-check"
unlink_stale_link "$HOME/.claude/skills/wiring-verify" "$REPO_ROOT/pi/skills/wiring-verify"
fi

# Codex
if wants codex; then
link "$REPO_ROOT/${FILES[2]}" "$HOME/.codex/AGENTS.md"
link_hooks "$HOME/.codex/hooks"
link_gate "$REPO_ROOT/codex/hooks.json" "$HOME/.codex/hooks.json"
# config.toml holds machine-local settings, so only its default model is set.
if [[ "$PROFILE" == personal ]]; then
  "$REPO_ROOT/codex/set-default-model.sh" "$HOME/.codex/config.toml" gpt-6-luna
fi
unlink_stale_link "$HOME/.codex/RTK.md" "$REPO_ROOT/codex/RTK.md"
# The shared skills moved from codex/skills to claude/skills; karpathy-guidelines is
# no longer linked, since the shared instructions cover it.
unlink_managed_skills "$HOME/.codex/skills" "$REPO_ROOT/codex/skills" "${RETIRED_SKILLS[@]}" "${SHARED_SKILLS[@]}" karpathy-guidelines before-done
# These were linked from claude/skills, so the line above does not match them.
unlink_managed_skills "$HOME/.codex/skills" "$REPO_ROOT/claude/skills" local-search karpathy-guidelines
link_skills "$REPO_ROOT/claude/skills" "$HOME/.codex/skills" "${SHARED_SKILLS[@]}"
unlink_stale_link "$HOME/.codex/skills/wiring-verify" "$REPO_ROOT/codex/skills/wiring-verify"
unlink_stale_link "$HOME/.codex/skills/before-done" "$REPO_ROOT/pi/skills/before-done"
unlink_stale_link "$HOME/.codex/skills/before-done" "$REPO_ROOT/claude/skills/before-done"
link "$REPO_ROOT/claude/skills/before-done" "$HOME/.codex/skills/done-check"
unlink_stale_link "$HOME/.codex/skills/wiring-verify" "$REPO_ROOT/pi/skills/wiring-verify"
fi

# Pi (skills auto-discover from ~/.pi/agent/skills/<name>/SKILL.md; extensions
# from ~/.pi/agent/extensions/<name>.ts or <name>/index.ts load unconditionally
# at startup, no project trust required; global instructions from
# ~/.pi/agent/AGENTS.md; prompt templates from ~/.pi/agent/prompts/<name>.md
# become /<name> slash commands)
#
# ~/.pi/agent/settings.json is deliberately NOT linked: pi rewrites it itself
# (/settings, package installs, lastChangelogVersion), so a symlink into this
# repo would mean pi editing tracked files behind your back. See pi/README.md
# for the settings this machine expects.
if wants pi; then
link "$REPO_ROOT/${FILES[4]}" "$HOME/.pi/agent/AGENTS.md"
link_hooks "$HOME/.pi/agent/hooks"
unlink_managed_skills "$HOME/.pi/agent/skills" "$REPO_ROOT/pi/skills" "${PROJECT_SKILLS[@]}" "${PI_STACK_SKILLS[@]}" karpathy-guidelines local-search local-summarize
# pi's own copies, replaced by the shared skills (grill by grilling).
unlink_managed_skills "$HOME/.pi/agent/skills" "$REPO_ROOT/pi/skills" before-done pre-pr-review live-validation grill
link_skills "$REPO_ROOT/pi/skills" "$HOME/.pi/agent/skills" "${PI_PORTABLE_SKILLS[@]}" "${PI_ONLY_PORTABLE_SKILLS[@]}"
link_skills "$REPO_ROOT/claude/skills" "$HOME/.pi/agent/skills" "${SHARED_SKILLS[@]}"
link "$REPO_ROOT/claude/skills/before-done" "$HOME/.pi/agent/skills/done-check"
link "$REPO_ROOT/pi/skills/wiring-verify" "$HOME/.pi/agent/skills/wiring-verify"
unlink_stale_link "$HOME/.pi/agent/extensions/rtk-rewrite.ts" "$REPO_ROOT/pi/extensions/rtk-rewrite.ts"
for f in "$REPO_ROOT"/pi/extensions/*.ts; do
  name="$(basename "$f")"
  if [[ " ${DISABLED_PI_EXTENSIONS[*]} " == *" $name "* ]]; then
    target="$HOME/.pi/agent/extensions/$name"
    if [[ -L "$target" && "$(readlink "$target")" == "$f" ]]; then
      rm "$target"
      echo "unlinked evidence-gated Pi extension: $target"
    fi
    continue
  fi
  if [[ "$name" == publish-gate.ts ]]; then
    link_gate "$REPO_ROOT/pi/extensions/$name" "$HOME/.pi/agent/extensions/$name"
  else
    link "$REPO_ROOT/pi/extensions/$name" "$HOME/.pi/agent/extensions/$name"
  fi
done
for d in "$REPO_ROOT"/pi/extensions/*/; do
  name="$(basename "$d")"
  link "$REPO_ROOT/pi/extensions/$name" "$HOME/.pi/agent/extensions/$name"
done
for f in "$REPO_ROOT"/pi/prompts/*.md; do
  name="$(basename "$f")"
  link "$REPO_ROOT/pi/prompts/$name" "$HOME/.pi/agent/prompts/$name"
done
fi

# Copilot CLI reads personal instructions from ~/.copilot/copilot-instructions.md only.
if wants copilot; then
link "$REPO_ROOT/${FILES[3]}" "$HOME/.copilot/copilot-instructions.md"
link_hooks "$HOME/.copilot/hooks"
link_gate "$REPO_ROOT/copilot/hooks.json" "$HOME/.copilot/hooks/agent-configs.json"
unlink_stale_link "$HOME/.copilot-instructions.md" "$REPO_ROOT/copilot/copilot-instructions.md"
unlink_stale_link "$HOME/.copilot/CLAUDE.md" "$REPO_ROOT/copilot/CLAUDE.md"
unlink_stale_link "$HOME/.github/copilot-instructions.md" "$REPO_ROOT/copilot/github-copilot-instructions.md"
# Copilot CLI reads ~/.copilot/skills/<name>/SKILL.md, from the same source as Claude.
unlink_managed_skills "$HOME/.copilot/skills" "$REPO_ROOT/copilot/skills" agent-brief pre-pr-review
unlink_managed_skills "$HOME/.copilot/skills" "$REPO_ROOT/codex/skills" "${RETIRED_SKILLS[@]}" "${SHARED_SKILLS[@]}"
link_skills "$REPO_ROOT/claude/skills" "$HOME/.copilot/skills" "${SHARED_SKILLS[@]}"
link "$REPO_ROOT/claude/skills/before-done" "$HOME/.copilot/skills/done-check"
fi

# pi-harness-hardening is now the authoritative source for everything
# pi-specific that's portable (no hardcoded machine paths or accounts). Most
# of pi/skills and pi/extensions above are themselves symlinks into that
# repo now, so the loops above already resolve through it. This machine's
# own private config -- ai-stack-local.ts's real provider registration,
# self-review's real account names, settings.json, project-skill-overlay.ts
# + its daytrix-*/testflight-cut skills, evals/, this AGENTS.md -- stays
# real (not symlinked) right here, deliberately never in pi-harness-hardening
# itself: that repo is meant to be publicly redistributable (see its own
# README's "Global vs. local"), and a symlink or a commit there would hand
# this machine's real config to anyone who clones or `pi install`s it.

# Claude Code mods (claude/mods/<name>/): installed from this repo as a folder
# marketplace, so Claude reads them from this checkout and an edit here
# applies on /reload-plugins. Run from the main checkout, never a worktree:
# the marketplace records this path.
CLAUDE_MODS=(agent-configs-guard commit-guard gh-account-guard)
install_claude_mods() {
  if ! command -v claude >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    echo "skipped Claude mods: needs claude and jq on PATH"
    return
  fi
  # A worktree's git dir differs from the common one; its path dies with the worktree.
  if [[ "$(git -C "$REPO_ROOT" rev-parse --git-dir)" != "$(git -C "$REPO_ROOT" rev-parse --git-common-dir)" ]]; then
    echo "skipped Claude mods: $REPO_ROOT is a worktree; rerun from the main checkout"
    return
  fi

  local entry source recorded here
  entry="$(claude plugin marketplace list --json | jq -c '.[] | select(.name == "agent-configs")')"
  source="$(jq -r '.source // empty' <<<"$entry")"
  if [[ -n "$entry" && "$source" != "directory" ]]; then
    echo "skipped Claude mods: marketplace agent-configs has source '$source', not this folder; remove it first"
    return
  fi
  # A fresh machine: sync the marketplace the linked settings declare, which keeps
  # its ~ path; `marketplace add` would write this machine's absolute path there.
  if [[ -z "$entry" ]]; then
    CLAUDE_CODE_SYNC_PLUGIN_INSTALL=1 MODEL_ROUTING_USAGE_CHECK=1 perl -e 'alarm shift; exec @ARGV' 120 \
      claude --setting-sources user -p /usage </dev/null >/dev/null 2>&1 || true
    entry="$(claude plugin marketplace list --json | jq -c '.[] | select(.name == "agent-configs")' || true)"
  fi
  # Compare resolved paths, so a trailing slash or a linked ~/code is not a move.
  # Removing the marketplace uninstalls its plugins, so do it only on a real move.
  here="$(cd "$REPO_ROOT" && pwd -P)"
  recorded="$(jq -r '.path // empty' <<<"$entry")"
  if [[ -n "$recorded" ]] && [[ "$(cd "$recorded" 2>/dev/null && pwd -P)" != "$here" ]]; then
    echo "re-pointing marketplace agent-configs: $recorded -> $REPO_ROOT"
    claude plugin marketplace remove agent-configs
    recorded=""
  fi
  if [[ -z "$recorded" ]]; then
    claude plugin marketplace add "$REPO_ROOT"
  fi

  local installed name
  installed="$(claude plugin list --json | jq -r '.[].id')"
  for name in "${CLAUDE_MODS[@]}"; do
    if ! grep -qx "$name@agent-configs" <<<"$installed"; then
      claude plugin install "$name@agent-configs"
    fi
  done
}
# The mods enforce this owner's accounts, so a work install leaves them out.
if wants claude && [[ "$PROFILE" == personal ]]; then
  install_claude_mods
fi

if [[ "$PROFILE" == work ]]; then
  for agent in claude codex copilot pi; do
    wants "$agent" || echo "note: $agent is not selected: its personal files are removed, and this install does not set up its hooks."
  done
fi

if [[ -n "$NOT_GATED" ]]; then
  echo "NOT GATED: these are not this repo's files, so that agent can publish unchecked:$NOT_GATED" >&2
  echo "Move them aside, or rerun with --force to replace them." >&2
  exit 1
fi
if wants codex; then
  echo "Codex skips a new or changed hook until you trust it: start codex, type /hooks, trust both."
fi
echo "Check that the hooks run (no model tokens): make check-hooks"
echo "done."
