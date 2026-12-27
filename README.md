# agent-configs

Agent instructions and skills used on this machine, organized by agent.

Research records from the pi.dev harness and local-model work (status, dated
history, plans, reports and the GitHub Pages presentation) live under
[`research/`](research/README.md). Nothing there is installed.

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

Run the model-routing script and fixture checks with `bash tests/model-routing/test.sh`, and the publish gate's with
`bash tests/done-gate/test.sh`. `make verify` runs those with the learn, template and codex-review
tests; `make verify-pi` runs the pi extensions' tests.

Default models when none is named: Claude Code uses `sonnet` (`claude/settings.json`); Codex uses `gpt-6-luna`,
which `install.sh` writes into `~/.codex/config.toml` on every run.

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
├── research/                  # pi harness and local-model research records (not installed)
├── claude/                    # Claude Code (CLI) — ~/.claude/
│   ├── CLAUDE.md              # Global instructions (GitHub accounts, code quality rules)
│   ├── settings.json          # Model, plugins, hook config
│   ├── hooks/
│   │   ├── format-on-edit.sh # PostToolUse hook: gofmt/dart format touched files
│   │   ├── bash-guard.sh     # PreToolUse hook: blocks backticks in inline commit/PR text, bg + trailing &
│   │   ├── complexity-on-edit.sh # PostToolUse hook: reports an edited Go/Python function over 25 decision points (needs gocyclo, ruff)
│   │   ├── usage-check.sh        # SessionStart hook: reports weekly usage and conserve mode
│   │   └── done-gate.py          # PreToolUse hook: a repo's check must pass before publishing
│   ├── mods/                  # Claude Code mods (hooks modules), installed via the root .claude-plugin/marketplace.json
│   │   ├── agent-configs-guard/ # Blocks edits through a symlink into this repo; names the source path
│   │   ├── commit-guard/      # Requires git commit -F / gh --body-file; blocks a Co-Authored-By: Claude trailer
│   │   └── gh-account-guard/  # push/merge/PR create as ljammula, gh pr review as narsimha-j
│   └── skills/
│       ├── agent-brief/       # Subagent briefs: model tier, foreground tests, shared resources, result checks
│       ├── before-done/       # Completion gate, installed as done-check for Claude and Codex (pi keeps its own)
│       ├── codex-review/      # Adversarial Codex review on a redacted copy, under the shared-plan guard (+ scripts/)
│       ├── domain-modeling/   # Vendored from mattpocock/skills: GLOSSARY.md and ADRs, called by grill-with-docs
│       ├── grill-with-docs/   # Vendored from mattpocock/skills: /grill-with-docs interview that writes the glossary and ADRs
│       ├── grilling/          # Vendored from mattpocock/skills: the interview, a round of questions at a time
│       ├── hallmark/          # Vendored from nutlope/hallmark: design skill for new pages, sloplint (see UPSTREAM.md)
│       ├── handoff/           # Handoff file in the notes repo and a start prompt for a new session
│       ├── karpathy-guidelines/ # Linked for Codex only (CLAUDE.md covers the rules for Claude)
│       ├── local-search/      # Trivial lookups via local SearXNG instead of cloud WebSearch, machine-conditional
│       ├── live-validation/   # "Done" = a live end-to-end run passed; exit bars, oracles, dated records
│       ├── local-summarize/   # Triage large logs via local model before reading into context, machine-conditional
│       ├── model-routing/     # Routes implementation, review, log triage, and lookups by budget
│       ├── pre-pr-review/     # Self-review passes before a PR + 2-round post-PR review cap
│       └── reverse-engineer-anything/ # Vendored from morluto/rea: drives the REA MCP server (see UPSTREAM.md)
│
├── codex/                     # OpenAI Codex CLI — ~/.codex/
│   ├── AGENTS.md              # Global instructions for Codex (+ local model and search notes)
│   └── skills/
│       └── local-summarize/   # Triage large logs via local model before reading into context, machine-conditional
│
├── copilot/                   # GitHub Copilot CLI — ~/.copilot/ + ~/.copilot-instructions.md
│   ├── CLAUDE.md              # Karpathy + before-done + release + self-review guidelines (+ machine-conditional local second-opinion notes)
│   ├── copilot-instructions.md         # ~/.copilot-instructions.md (global)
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
| `claude/settings.json` | `~/.claude/settings.json` |
| `claude/hooks/format-on-edit.sh` | `~/.claude/hooks/format-on-edit.sh` |
| `claude/hooks/complexity-on-edit.sh` | `~/.claude/hooks/complexity-on-edit.sh` |
| `claude/hooks/usage-check.sh` | `~/.claude/hooks/usage-check.sh` |
| `claude/hooks/agent-needs-model.sh` | `~/.claude/hooks/agent-needs-model.sh` |
| `claude/hooks/done-gate.py` | `~/.claude/hooks/done-gate.py` |
| `claude/skills/<name>/` (whole dir) | `~/.claude/skills/<name>` |
| `claude/mods/<name>/` | Not linked: `claude plugin install <name>@agent-configs` from the folder marketplace `agent-configs` (this checkout) |
| `codex/AGENTS.md` | `~/.codex/AGENTS.md` |
| `claude/skills/<name>/` for karpathy-guidelines and the shared skills | `~/.codex/skills/<name>` |
| `claude/skills/before-done/` | `~/.claude/skills/done-check`, `~/.codex/skills/done-check` |
| `copilot/CLAUDE.md` | `~/.copilot/CLAUDE.md` |
| `copilot/copilot-instructions.md` | `~/.copilot-instructions.md` |
| `copilot/skills/<name>/`, `claude/skills/live-validation/` | `~/.copilot/skills/<name>` |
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
| `local-search`, `pre-pr-review`, `live-validation` | Claude, Codex | `claude/skills/` (one agent-neutral copy, linked for both) |
| `local-summarize` | None while the local Qwen model is paused | `codex/skills/` |
| `karpathy-guidelines` | Codex | `claude/skills/karpathy-guidelines`, also the source of the `learn/` concept; not linked for Claude (Claude's CLAUDE.md covers these rules) |
| `agent-brief`, `model-routing`, `reverse-engineer-anything`, `hallmark`, `grill-with-docs`, `grilling`, `domain-modeling`, `handoff`, `codex-review` | Claude | `claude/skills/` |
| `done-check` | Claude, Codex | `claude/skills/before-done` (copied from pi-harness-hardening `e81677d`; also the `learn/` concept's source) |
| `before-done` | pi | `pi/skills/before-done` |
| `pre-pr-review`, `agent-brief` (adapted), `live-validation` | Copilot | `copilot/skills/`, `claude/skills/live-validation` |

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

### done-check
Completion gate before reporting a task done: the repository's own `verify` or
`before-done` skill, diff review, lint, format, tests, CI status and review
threads. It lives in `claude/skills/before-done` but installs as `done-check`,
because a personal skill hides a repository skill of the same name.

### done-gate hook
`claude/hooks/done-gate.py` runs a repository's `scripts/check.sh`,
`make verify` or `make check` before `gh pr create`, `gh pr ready` or a push to
`main`/`master`, and blocks the command if it fails or the tree is not
committed. Only repositories whose `origin` owner is in `DONE_GATE_OWNERS`
(default `ljammula`) on github.com; a repository with no check command is not
gated. Branch
pushes and draft PRs pass. Where a workflow already runs checks on pull
requests, PRs are left to CI and only the push to `main` is gated. A command that commits or switches branch and then
publishes is blocked, so the publish runs on its own. A check longer than 14
minutes (`DONE_GATE_TIMEOUT`) blocks. `gh pr merge`, `gh api`, aliases and
scripts that push are not seen: it catches habits, not a deliberate workaround.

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
Not installed while the local Qwen model is paused (see `install.sh` to restore it).
Triage a large log/output/JSONL file through the resident local model before reading it into Claude's own context; it flags line ranges worth a direct read, not a trusted digest. Machine-conditional on the local model port being reachable.

### model-routing
Chooses the cheapest model and tool that can do each job (with list prices), and follows the weekly budget.

### Auditing third-party skills
Popularity is not a trust signal, because an installed `SKILL.md` becomes part of
the assistant's context. Snyk's 2026 "ToxicSkills" scan reported injected
payloads in 36% of the skills it tested (1,467 malicious payloads), and
`Graphify-Labs/graphify` was held to the same audit in 2026-09 despite real
GitHub activity.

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

RTK is not part of the current configuration; `install.sh` removes links
from older installs.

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
