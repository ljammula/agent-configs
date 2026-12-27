#!/bin/bash
# Symlink this repo's configs/skills into the live locations each agent
# reads from (~/.claude, ~/.codex, ~/.copilot). Symlinking whole skill
# directories (not just SKILL.md) means scripts/ subdirs and future files
# stay live-synced automatically -- no separate copy step, ever.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORCE="${1:-}"

# One copy each in claude/skills, linked for Claude, Codex and (live-validation)
# Copilot. codex/skills holds only local-summarize, which is not linked now.
SHARED_SKILLS=(pre-pr-review live-validation)
# Pi-only global skills: no claude/skills or codex/skills counterpart exists,
# so these aren't in SHARED_SKILLS (link_skills silently skips a name whose
# source dir is missing, but calling them "portable" when they're not would
# be misleading). Adapted from https://github.com/mattpocock/skills for pi's
# single-agent, no-subagent, small-context constraints -- see
# pi/skills/<name>/SKILL.md for what didn't port (code-review's parallel
# sub-agents, research's background agent).
PI_ONLY_PORTABLE_SKILLS=(tdd diagnosing-bugs resolving-merge-conflicts grill)
# PI_STACK_SKILLS is intentionally gone as a global link list: these used to
# ship into every session's system prompt regardless of repo (~1,790 of the
# harness's measured ~7,036-token startup tax, research/pi-harness-validation-status.md).
# stack-skill-overlay.ts now loads only the ones a repo's own evidence
# matches, same pattern as PROJECT_SKILLS below. The names stay here as the
# canonical list this script un-links on upgrade from machines still holding
# the old global symlinks.
PI_STACK_SKILLS=(go-service python-service flutter-app typescript-service postgres-change kafka-processing temporal-go gcp-deploy)
# karpathy-guidelines is linked for Codex only (its AGENTS.md loads it), from
# claude/skills, which is also the learn concept's source. Claude's CLAUDE.md
# carries the same rules, so the Claude link is removed. Pi gets them from
# karpathy-guardrail.ts, so the skill is unlinked there too.
PI_PORTABLE_SKILLS=(local-summarize docs-verify pre-pr-review live-validation)
# Claude-only global skills: agent-brief (Copilot has its own adapted copy),
# model-routing, handoff, and codex-review (it drives the Codex CLI).
# reverse-engineer-anything is vendored from morluto/rea and hallmark from
# nutlope/hallmark, and grill-with-docs, grilling and domain-modeling from
# mattpocock/skills (see each UPSTREAM.md); rea's MCP server is registered
# separately with `claude mcp add`.
CLAUDE_ONLY_SKILLS=(agent-brief model-routing reverse-engineer-anything hallmark grill-with-docs grilling domain-modeling handoff codex-review)
COPILOT_SKILLS=(pre-pr-review agent-brief)
COPILOT_SHARED_SKILLS=(live-validation)
# Skills removed from this repo (unused, or switched off). The install still
# unlinks them from machines that hold the old links. pi/skills keeps its own.
RETIRED_SKILLS=(backend-dev frontend-dev feature-dev pr-remediate release self-review testflight-cut
  docs-verify harvest-learnings project-bootstrap wiring-verify buildgate-retro buildgate-bundle
  local-search)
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

# Claude Code
link "$REPO_ROOT/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
unlink_stale_link "$HOME/.claude/RTK.md" "$REPO_ROOT/claude/RTK.md"
link "$REPO_ROOT/claude/settings.json" "$HOME/.claude/settings.json"
link "$REPO_ROOT/claude/agents/Explore.md" "$HOME/.claude/agents/Explore.md"
unlink_stale_link "$HOME/.claude/hooks/rtk-rewrite.sh" "$REPO_ROOT/claude/hooks/rtk-rewrite.sh"
link "$REPO_ROOT/claude/hooks/format-on-edit.sh" "$HOME/.claude/hooks/format-on-edit.sh"
link "$REPO_ROOT/claude/hooks/bash-guard.sh" "$HOME/.claude/hooks/bash-guard.sh"
link "$REPO_ROOT/claude/hooks/complexity-on-edit.sh" "$HOME/.claude/hooks/complexity-on-edit.sh"
link "$REPO_ROOT/claude/hooks/usage-check.sh" "$HOME/.claude/hooks/usage-check.sh"
link "$REPO_ROOT/claude/hooks/agent-needs-model.sh" "$HOME/.claude/hooks/agent-needs-model.sh"
link "$REPO_ROOT/claude/hooks/done-gate.py" "$HOME/.claude/hooks/done-gate.py"
unlink_managed_skills "$HOME/.claude/skills" "$REPO_ROOT/claude/skills" "${RETIRED_SKILLS[@]}" karpathy-guidelines local-summarize
# local-summarize is paused for Claude while the local Qwen model is off.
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

# Codex
link "$REPO_ROOT/codex/AGENTS.md" "$HOME/.codex/AGENTS.md"
# config.toml holds machine-local settings, so only its default model is set.
"$REPO_ROOT/codex/set-default-model.sh" "$HOME/.codex/config.toml" gpt-6-luna
unlink_stale_link "$HOME/.codex/RTK.md" "$REPO_ROOT/codex/RTK.md"
# The shared skills and karpathy-guidelines moved from codex/skills to claude/skills.
unlink_managed_skills "$HOME/.codex/skills" "$REPO_ROOT/codex/skills" "${RETIRED_SKILLS[@]}" "${SHARED_SKILLS[@]}" karpathy-guidelines before-done local-summarize
# local-search was linked from claude/skills, so the line above does not match it.
unlink_managed_skills "$HOME/.codex/skills" "$REPO_ROOT/claude/skills" local-search
# local-summarize is paused for Codex too while the local Qwen model is off.
# To bring it back: link_skills "$REPO_ROOT/codex/skills" "$HOME/.codex/skills" local-summarize
link_skills "$REPO_ROOT/claude/skills" "$HOME/.codex/skills" "${SHARED_SKILLS[@]}" karpathy-guidelines
unlink_stale_link "$HOME/.codex/skills/wiring-verify" "$REPO_ROOT/codex/skills/wiring-verify"
unlink_stale_link "$HOME/.codex/skills/before-done" "$REPO_ROOT/pi/skills/before-done"
unlink_stale_link "$HOME/.codex/skills/before-done" "$REPO_ROOT/claude/skills/before-done"
link "$REPO_ROOT/claude/skills/before-done" "$HOME/.codex/skills/done-check"
unlink_stale_link "$HOME/.codex/skills/wiring-verify" "$REPO_ROOT/pi/skills/wiring-verify"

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
link "$REPO_ROOT/pi/AGENTS.md" "$HOME/.pi/agent/AGENTS.md"
unlink_managed_skills "$HOME/.pi/agent/skills" "$REPO_ROOT/pi/skills" "${PROJECT_SKILLS[@]}" "${PI_STACK_SKILLS[@]}" karpathy-guidelines local-search
link_skills "$REPO_ROOT/pi/skills" "$HOME/.pi/agent/skills" "${PI_PORTABLE_SKILLS[@]}" "${PI_ONLY_PORTABLE_SKILLS[@]}"
link "$REPO_ROOT/pi/skills/before-done" "$HOME/.pi/agent/skills/before-done"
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
  link "$REPO_ROOT/pi/extensions/$name" "$HOME/.pi/agent/extensions/$name"
done
for d in "$REPO_ROOT"/pi/extensions/*/; do
  name="$(basename "$d")"
  link "$REPO_ROOT/pi/extensions/$name" "$HOME/.pi/agent/extensions/$name"
done
for f in "$REPO_ROOT"/pi/prompts/*.md; do
  name="$(basename "$f")"
  link "$REPO_ROOT/pi/prompts/$name" "$HOME/.pi/agent/prompts/$name"
done

# Copilot
link "$REPO_ROOT/copilot/CLAUDE.md" "$HOME/.copilot/CLAUDE.md"
link "$REPO_ROOT/copilot/copilot-instructions.md" "$HOME/.copilot-instructions.md"
unlink_stale_link "$HOME/.github/copilot-instructions.md" "$REPO_ROOT/copilot/github-copilot-instructions.md"
# Copilot CLI reads ~/.copilot/skills/<name>/SKILL.md. pre-pr-review and
# agent-brief are adapted to Copilot's own commands (/review, /rubber-duck,
# fleet subagents); live-validation reuses the shared claude/skills copy.
link_skills "$REPO_ROOT/copilot/skills" "$HOME/.copilot/skills" "${COPILOT_SKILLS[@]}"
unlink_managed_skills "$HOME/.copilot/skills" "$REPO_ROOT/codex/skills" "${RETIRED_SKILLS[@]}" "${COPILOT_SHARED_SKILLS[@]}"
link_skills "$REPO_ROOT/claude/skills" "$HOME/.copilot/skills" "${COPILOT_SHARED_SKILLS[@]}"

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
install_claude_mods

echo "done."
