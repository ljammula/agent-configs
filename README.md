# agent-configs

Agent instructions and skills used on this machine, organized by agent.

**pi harness validation status** (what's adopted vs. not, and why): see
[pi-harness-validation-status.md](pi-harness-validation-status.md).

**Colleague-facing presentation** of the whole pi.dev harness project —
headline results, extension status, open items, and links to individual
deep-dive reports: [index.html](index.html), also live via GitHub Pages at
https://ljammula.github.io/agent-configs/ (public, since this repo is
public). Individual reports live under [`reports/`](reports/); the current
one is [reports/qwen38-pi-harness-report.html](reports/qwen38-pi-harness-report.html).
A dated [timeline.html](timeline.html) walks every milestone from the
project's start through the current state, each with its result and a link
to the underlying evidence.

**Qwen3.8-27B thinking/temperature tuning (2026-08-17):** the local
Qwen3.8 route was running with thinking disabled and undocumented greedy
decoding; fixing both (plus a developer-role regression found along the
way) flipped a replicated 0/4 result on a controlled task to a replicated
4/4.
Full research trail: [qwen38-agentic-coding-tuning-research.md](qwen38-agentic-coding-tuning-research.md).
Narrative entry: [pi-harness-history.md](pi-harness-history.md).

**Current-machine Pi audit (2026-08-03):** the hardening plan is implemented
locally. Pi 0.83.0 now has a pinned TypeScript contract suite, current-diff
quality gate, truthful reviewer configuration, project-scoped DayTrix overlay,
stack routing, external-effect guard, symlink-safe path checks, versioned trace
records, and a Docker containment profile. The same-model reviewer is disabled
by default because it has not earned independent-review status. Docker is not
installed on this host, so the containment profile is statically verified but
its escape matrix remains unproven. See
[pi-harness-validation-status.md](pi-harness-validation-status.md) for current
status, [pi-harness-history.md](pi-harness-history.md) for the full dated
investigation, and [`pi/evals/`](pi/evals/) for exact evidence.

The local inference routes used by the machine-conditional skills are recorded
in [local-ai-stack.md](local-ai-stack.md), including current model ids, runtime
versions, measured throughput, client rules, and the rollback validation
boundary.

## Install

Prerequisite: clone `pi-harness-hardening` next to this repo, in the same
parent directory. The `pi/` links are relative, so they break if it lives
anywhere else:

```text
~/code/agent-configs
~/code/pi-harness-hardening
```

```bash
./install.sh            # symlink managed config into Claude, Codex, Copilot, and Pi homes
./install.sh --force     # also replace any existing file/dir at the target that isn't already linked here
```

Run the model-routing script and fixture checks with `bash tests/model-routing/test.sh`.

Idempotent and safe to rerun anytime (e.g. after pulling new skills). Skill
directories are symlinked whole — not just `SKILL.md` — so a skill's
`scripts/` subdir and any future files in it are picked up automatically,
with no separate sync step. Without `--force`, an existing real file/dir at
a target path is left alone and reported as skipped, so it won't silently
clobber machine-specific customizations.

## Structure

```
agent-configs/
├── local-ai-stack.md         # Current local model routes, performance, and client rules
├── claude/                    # Claude Code (CLI) — ~/.claude/
│   ├── CLAUDE.md              # Global instructions (GitHub accounts, code quality rules)
│   ├── RTK.md                 # RTK token-killer reference for Claude
│   ├── settings.json          # Model, plugins, hook config
│   ├── hooks/
│   │   ├── rtk-rewrite.sh    # PreToolUse hook: rewrites Bash commands via rtk
│   │   ├── format-on-edit.sh # PostToolUse hook: gofmt/dart format touched files
│   │   ├── bash-guard.sh     # PreToolUse hook: blocks backticks in inline commit/PR text, bg + trailing &
│   │   ├── complexity-on-edit.sh # PostToolUse hook: reports an edited Go/Python function over 25 decision points (needs gocyclo, ruff)
│   │   └── usage-check.sh        # SessionStart hook: reports weekly usage and conserve mode
│   ├── mods/                  # Claude Code mods (hooks modules), installed via the root .claude-plugin/marketplace.json
│   │   ├── agent-configs-guard/ # Blocks edits through a symlink into this repo; names the source path
│   │   ├── commit-guard/      # Requires git commit -F / gh --body-file; blocks a Co-Authored-By: Claude trailer
│   │   └── gh-account-guard/  # push/merge/PR create as ljammula, gh pr review as narsimha-j
│   └── skills/
│       ├── agent-brief/       # Subagent briefs: model tier, foreground tests, shared resources, result checks
│       ├── before-done/       # Source of the learn concept; the installed copy is pi/skills/before-done
│       ├── codex-review/      # Adversarial Codex review on a redacted copy, under the shared-plan guard (+ scripts/)
│       ├── domain-modeling/   # Vendored from mattpocock/skills: GLOSSARY.md and ADRs, called by grill-with-docs
│       ├── grill-with-docs/   # Vendored from mattpocock/skills: /grill-with-docs interview that writes the glossary and ADRs
│       ├── grilling/          # Vendored from mattpocock/skills: the interview, a round of questions at a time
│       ├── hallmark/          # Vendored from nutlope/hallmark: design skill for new pages, sloplint (see UPSTREAM.md)
│       ├── handoff/           # Handoff file in the notes repo and a start prompt for a new session
│       ├── karpathy-guidelines/ # Source of the learn concept; not linked for Claude (CLAUDE.md covers the rules)
│       ├── local-search/      # Trivial lookups via local SearXNG instead of cloud WebSearch, machine-conditional
│       ├── live-validation/   # "Done" = a live end-to-end run passed; exit bars, oracles, dated records
│       ├── local-summarize/   # Triage large logs via local model before reading into context, machine-conditional
│       ├── model-routing/     # Routes implementation, review, log triage, and lookups by budget
│       ├── pre-pr-review/     # Self-review passes before a PR + 2-round post-PR review cap
│       └── reverse-engineer-anything/ # Vendored from morluto/rea: drives the REA MCP server (see UPSTREAM.md)
│
├── codex/                     # OpenAI Codex CLI — ~/.codex/
│   ├── AGENTS.md              # Global instructions for Codex (+ local execution harness note)
│   ├── RTK.md                 # RTK token-killer reference for Codex
│   └── skills/
│       ├── karpathy-guidelines/
│       ├── local-search/      # Trivial lookups via local SearXNG instead of cloud search, machine-conditional
│       ├── local-summarize/   # Triage large logs via local model before reading into context, machine-conditional
│       ├── live-validation/
│       └── pre-pr-review/
│
├── copilot/                   # GitHub Copilot CLI — ~/.copilot/ + ~/.github/
│   ├── CLAUDE.md              # Karpathy + before-done + release + self-review guidelines (+ machine-conditional local second-opinion notes)
│   ├── copilot-instructions.md         # ~/.copilot-instructions.md (global)
│   ├── github-copilot-instructions.md  # ~/.github/copilot-instructions.md
│   └── skills/                # ~/.copilot/skills/ (Copilot CLI SKILL.md format)
│       ├── agent-brief/       # Adapted: fleet subagents, /tasks
│       └── pre-pr-review/     # Adapted: /review + /rubber-duck
│
└── pi/                        # pi coding agent — ~/.pi/agent/  (see pi/README.md)
    ├── AGENTS.md              # Global instructions, tuned for the local model (96K window)
    ├── settings.json          # Tracked reference; intentionally not linked into ~/.pi/agent/
    ├── extensions/            # pi ships no MCP/plan-mode/todos/web-search; these add them
    │   ├── ai-stack-local.ts       # Resident ai-stack provider (:8080 code + triage)
    │   ├── full-stack-dev.ts       # Generic autonomous plan/chunk/test/debug workflow
    │   ├── karpathy-guardrail.ts   # Appends karpathy rules to every system prompt
    │   ├── rtk-rewrite.ts          # Port of claude/hooks/rtk-rewrite.sh to tool_call
    │   ├── format-on-edit.ts       # Port of claude/hooks/format-on-edit.sh to tool_result
    │   ├── searxng-search.ts       # web_search tool via local SearXNG (no cloud API key)
    │   ├── protected-paths.ts      # write/edit guard with realpath/symlink containment
    │   ├── external-effects.ts     # blocks deploy/publish/prod mutation without opt-in
    │   ├── quality-gate.ts         # final-diff canonical verification, bounded correction
    │   ├── stack-router.ts         # names the matching stack skill(s) in an explicit nudge
    │   ├── stack-skill-overlay.ts  # loads only the matching stack skill(s), not all 8 globally
    │   ├── project-skill-overlay.ts # DayTrix workflows only for its exact Git remote
    │   ├── continuation-nudge.ts   # Evidence-gated source; not installed by default
    │   ├── cross-model-review.ts   # Explicit independent route or labeled self-review
    │   ├── lib/                     # Shared verification and trace support, not entry points
    │   ├── co-change-suggest.ts    # Evidence-gated source; not installed by default
    │   ├── git-safety.ts           # Blocks selected destructive git commands
    │   ├── plan-mode/              # Vendored: /plan read-only exploration
    │   ├── todo.ts                 # Vendored: task list with persistent state
    │   ├── git-checkpoint.ts       # Vendored: stash checkpoints for /fork restore
    │   └── notify.ts               # Vendored + hasUI gate: terminal notification on finish
    ├── containment/           # read-only-root Docker profile for unattended runs
    ├── tests/                 # pinned public-API extension contract tests
    ├── prompts/               # /review, /before-done, /wire, /l10n slash commands
    └── skills/                # portable cores, stack skills, and gated DayTrix overlays
```

## Install locations

`install.sh` is the source of truth for these; the table is a reference.

| File/dir in repo | Symlink target |
|---|---|
| `claude/CLAUDE.md` | `~/.claude/CLAUDE.md` |
| `claude/RTK.md` | `~/.claude/RTK.md` |
| `claude/settings.json` | `~/.claude/settings.json` |
| `claude/hooks/rtk-rewrite.sh` | `~/.claude/hooks/rtk-rewrite.sh` |
| `claude/hooks/format-on-edit.sh` | `~/.claude/hooks/format-on-edit.sh` |
| `claude/hooks/complexity-on-edit.sh` | `~/.claude/hooks/complexity-on-edit.sh` |
| `claude/hooks/usage-check.sh` | `~/.claude/hooks/usage-check.sh` |
| `claude/hooks/agent-needs-model.sh` | `~/.claude/hooks/agent-needs-model.sh` |
| `claude/skills/<name>/` (whole dir) | `~/.claude/skills/<name>` |
| `claude/mods/<name>/` | Not linked: `claude plugin install <name>@agent-configs` from the folder marketplace `agent-configs` (this checkout) |
| `codex/AGENTS.md` | `~/.codex/AGENTS.md` |
| `codex/RTK.md` | `~/.codex/RTK.md` |
| `codex/skills/<name>/` (whole dir) | `~/.codex/skills/<name>` |
| `copilot/CLAUDE.md` | `~/.copilot/CLAUDE.md` |
| `copilot/copilot-instructions.md` | `~/.copilot-instructions.md` |
| `copilot/github-copilot-instructions.md` | `~/.github/copilot-instructions.md` |
| `copilot/skills/<name>/`, `codex/skills/live-validation/` | `~/.copilot/skills/<name>` |
| `pi/AGENTS.md` | `~/.pi/agent/AGENTS.md` |
| `pi/extensions/<name>.ts`, `pi/extensions/<name>/` | `~/.pi/agent/extensions/<name>` |
| `pi/prompts/<name>.md` | `~/.pi/agent/prompts/<name>.md` |
| `pi/skills/<name>/` (whole dir) | `~/.pi/agent/skills/<name>` |

`pi/settings.json` records the settings this machine expects, but
`~/.pi/agent/settings.json` is deliberately not linked — pi rewrites it itself.
See [pi/README.md](pi/README.md) for details.

## Skills

### Scope and portability

| Skill | Agents | Source |
|---|---|---|
| `local-search`, `pre-pr-review`, `live-validation` | Claude, Codex | `claude/skills/`, `codex/skills/` (Codex copies are agent-neutral) |
| `local-summarize` | Codex (paused for Claude while the local Qwen model is off) | `codex/skills/` |
| `karpathy-guidelines` | Codex | `codex/skills/`; `claude/skills/karpathy-guidelines` is the stamped source of the `learn/` concept, not linked (Claude's CLAUDE.md covers these rules) |
| `agent-brief`, `model-routing`, `reverse-engineer-anything`, `hallmark`, `grill-with-docs`, `grilling`, `domain-modeling`, `handoff`, `codex-review` | Claude | `claude/skills/` |
| `before-done` | Claude, Codex, pi | installed from `pi/skills/before-done` (links into `~/code/pi-harness-hardening`); `claude/skills/before-done` is the stamped source of the `learn/` concept |
| `pre-pr-review`, `agent-brief` (adapted), `live-validation` | Copilot | `copilot/skills/`, `codex/skills/` |

Of mattpocock/skills, only `grill-with-docs` and the two skills it calls
(`grilling`, `domain-modeling`) are vendored here (see each UPSTREAM.md). The
`mattpocock-skills@claude-plugins-official` plugin is off: its other skills
(`tdd`, `implement`, `to-spec`, `code-review`, `handoff` and more) overlap
this repo's skills and CLAUDE.md.

`install.sh` unlinks `RETIRED_SKILLS` (removed from this repo) from machines
that still hold their links. A skill that depends on one app's architecture,
commands or accounts belongs in that app's repository, not here. Each direct
child of an agent's `skills/` directory is one skill containing `SKILL.md`.

### agent-brief
Writes a subagent's brief and picks its model tier.

### before-done
Completion gate before reporting a task done: diff review, lint, format,
tests, CI status and review threads.

### codex-review
Adversarial Codex review of a finished change: a `git archive` copy with names
redacted, a prompt of falsifiable claims, `codex exec -s read-only` under
`scripts/codex-guard.sh` (reads the plan from the Codex app server through
`scripts/plan-usage.py`; refuses to start beside another Codex job, at 40% of
the shared plan's 5-hour window, when usage is not allowed or unreadable; stops
the job at 80%), then each finding
reproduced on the live code before it is accepted. Tests: `bash tests/codex-review/test.sh`.

### handoff
Handoff for a new session: answers whether to hand off, writes
`HANDOFF-<date>-<topic>.md` in the project's notes repo (start prompt, state
table, next steps with commands), updates `STATUS.md` and the history file,
and prints the start prompt.

### karpathy-guidelines
Coding discipline rules: think before coding, simplicity first, surgical changes, goal-driven execution with verifiable success criteria. Linked for Codex only.

### live-validation
"Done" means a live end-to-end run passed: exit bars, oracles, dated records.

### local-search
Route trivial, low-stakes lookups (API signatures, error messages, version/changelog checks) to a local SearXNG instance instead of cloud WebSearch. Machine-conditional on the SearXNG port being reachable.

### local-summarize
Triage a large log/output/JSONL file through the resident local model before reading it into Claude's own context; it flags line ranges worth a direct read, not a trusted digest. Machine-conditional on the local model port being reachable.

### model-routing
Chooses the model and tool for implementation, review, log triage and lookups by weekly budget.

### hallmark
Third-party design skill vendored from [nutlope/hallmark](https://github.com/nutlope/hallmark) (MIT) at the commit in
`UPSTREAM.md`, after a prompt-injection/exfiltration audit. Runs when asked to build a new page or site, or when named
(`/hallmark redesign <path>`, `/hallmark audit <path>`): a floor of hard rules, a dealt theme, and `scripts/sloplint.mjs`
(static lint; `--render` needs Puppeteer and Chrome). Image generation is off unless `TOGETHER_API_KEY` is set. The
edit-time lint hook (`scripts/install-hook.mjs`) is not installed. To update, re-audit and copy the payload listed in
`UPSTREAM.md`.

### pre-pr-review
Self-review passes before a PR, and a cap of two post-PR review rounds.

### reverse-engineer-anything
Third-party skill vendored from [morluto/rea](https://github.com/morluto/rea) (MIT) at the commit in `UPSTREAM.md`, after a prompt-injection/exfiltration audit. Routes reverse-engineering targets (native binaries, JS/Electron, .NET, APKs, captures) to REA's MCP tools. Needs the REA MCP server registered: `claude mcp add --scope user rea -- node ~/code/rea/scripts/rea.mjs mcp`. To update, re-audit the new `.agents/skills/reverse-engineer-anything/` and copy it over.

## Mods

Claude Code mods: hooks modules in `claude/mods/<name>/`, listed in
`.claude-plugin/marketplace.json`. `install.sh` adds this checkout as the
folder marketplace `agent-configs` and installs each mod at user scope.
Claude reads them from this folder, so an edit here applies on
`/reload-plugins`.

| Mod | Hooks | Does |
|---|---|---|
| `agent-configs-guard` | `tool.call` Edit, Write, NotebookEdit | Denies a path that lands in `~/code/agent-configs` only through a symlink; the reason names the source path |
| `commit-guard` | `tool.call` Bash | Denies `git commit -m/-am/--message` and `gh pr/issue create/edit/comment/review --body/-b`; denies a `git commit -F` file holding `Co-Authored-By: Claude` |
| `gh-account-guard` | `tool.call` Bash | Denies `git push`, `gh pr create/merge`, `gh release create` unless the active account is `ljammula`, and `gh pr review` unless it is `narsimha-j`; follows `gh auth switch -u/--user` within the command, and refuses a gated command after a bare `gh auth switch` |

Limits:

- The guards fail open: a hook that throws logs a line and lets the call run.
- Shell commands are split on `&&`, `||`, `;`, `|` and newlines without
  honouring quotes: best effort. A heredoc whose text holds a gated command
  after `&&` can be refused; write such files with the Write tool.
- Commands are recognised behind `VAR=x`, `rtk` / `rtk proxy` and git's
  global options (`-C`, `-c`, `--flag`); other wrappers are not.
- `commit-guard` reads the `-F` file before the command runs, so it misses
  a file written by the same command. It follows `cd dir` segments (also in
  a `( ... )` subshell) and each `git -C dir` to find a relative file, and
  refuses a relative file after a `cd` it cannot follow (`$VAR`, `cd -`, bare
  `cd`).
- `agent-configs-guard` relies on the engine folding `..` in Edit/Write
  paths before hooks run (the tool writes the folded path); it follows a
  dangling link's target with `readlink`.
- `install.sh` skips the mods from a worktree, and re-points the
  `agent-configs` marketplace when it was recorded at another path.

Check a mod:

```bash
claude plugin validate claude/mods/<name>
claude plugin test claude/mods/<name>
```

## RTK

Paused for Claude while `rtk` is not installed: `claude/CLAUDE.md` does not
import `RTK.md` and `claude/settings.json` does not register `rtk-rewrite.sh`
(both files stay linked). To turn it back on, install `rtk`, add `@RTK.md` to
the end of `claude/CLAUDE.md` and the hook to the Bash `PreToolUse` entry.

[RTK (Rust Token Killer)](https://github.com/rtk-ai/rtk) is a CLI proxy that reduces token usage 60-90% by filtering/compressing command output. Codex and pi prefix shell commands with `rtk`; Claude is paused (above).

## Documentation map

Three kinds of `.md` file live in this repo, and they're not redundant with
each other even where they cover the same extensions or the same runs --
each answers a different question:

- **Living status** — updated in place, always describes the current
  state. [pi-harness-validation-status.md](pi-harness-validation-status.md)
  (what's adopted vs. not, per extension, with real trial counts) and
  [local-ai-stack.md](local-ai-stack.md) (current local model routes,
  performance, client rules) are the two files to read for "is X actually
  working right now."
- **Plans** (`plans/*.md`, plus [pi/todo-app-hardening-plan.md](pi/todo-app-hardening-plan.md)) —
  an implementation contract written before or during a body of work, each
  carrying its own status line. Once a plan's status reads "implemented" or
  "complete," treat the living-status doc above as the current source of
  truth on whether it actually holds up, not the plan itself.
- **Dated snapshots** — a record of a specific investigation, review, or
  build run at the time it happened. Not append-only: several of these
  carry an in-place "Historical snapshot"/correction banner pointing at
  whichever living doc superseded their overall claims, but that doesn't
  mean the body text below the banner is frozen -- some (e.g.
  `history/claude-pi-quality-extensions-review-feedback.md`,
  `history/pi-real-task-report-personal-budget-simplifier.md`) later received
  their own in-place correction rounds when a specific finding turned out
  to be wrong, same-day or after. Read the banner for current status, but
  don't assume everything past it is untouched history.
  [pi-harness-history.md](pi-harness-history.md) is the main dated
  narrative (full investigation log, one entry per finding).
  `history/` holds standalone dated snapshots kept for provenance (see
  [history/README.md](history/README.md)):
  [history/fable-review-all-customizations.md](history/fable-review-all-customizations.md)
  and [history/claude-pi-quality-extensions-review-feedback.md](history/claude-pi-quality-extensions-review-feedback.md)
  are independent-review passes from 2026-07-24;
  [history/pi-real-task-report-daily-briefing-screen.md](history/pi-real-task-report-daily-briefing-screen.md)
  and [history/pi-real-task-report-personal-budget-simplifier.md](history/pi-real-task-report-personal-budget-simplifier.md)
  are transcript-sourced (not self-reported) observation reports from real
  delegated builds.
- **Presentations** — a standalone, non-technical writeup of a specific
  finding, meant to be opened directly in a browser and shared, not read
  as markdown. [pi-goal-gate-research.html](pi-goal-gate-research.html)
  covers the three live `/goal` trials documented in `pi-harness-history.md`'s
  `/goal` (`goal-gate.ts`) update entries.

If a claim in a dated snapshot and the living status doc ever disagree,
the living status doc wins -- it's the one that gets corrected when a
belief turns out to be wrong.

## Learning hub export

| Path | Holds |
|---|---|
| `learn/concepts/*.json` | One "building with agents" concept per skill: explanation plus three quiz checks, or an optional `exercise` (starter repo, tag, check command) with zero or three checks |
| `learn/stamp.py` | Owner tool: records a review (login, date, content hash) in a concept file |
| `learn/export.py` | Writes `bundle.json` and `manifest.json` for the public learning hub |
| `templates/` | Files to copy into a project, not installed: `AGENTS.md` (a repo's agent guide skeleton) and `guard-effects/.claude/` (a project hook blocking pushes, publishes, remote shells and non-local HTTP writes); see `templates/README.md` |

Only concepts the owner stamped export; unstamped drafts are skipped. A
concept edited after its stamp fails the export until it is re-stamped. The
export also fails if a stamped concept's `skill` is not a file in this repo,
or if any exported text matches a deny-list word.

```bash
python3 learn/export.py --list
python3 learn/export.py --out DIR --deny FILE --commit SHA
```
