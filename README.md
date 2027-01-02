# agent-configs

Agent instructions, skills and hooks for Claude Code, Codex, GitHub Copilot CLI and pi, the same on every machine.

## One source, several agents

| Thing | Edit | Each agent gets |
|---|---|---|
| Instructions | `instructions/`: `core.md` (all agents), `shared-skills.md`, `claude.md`, `pi.md`, and the personal parts `personal.md`, `local-models.md`, `pi-local.md`; then `make instructions` | Its own generated file (`claude/CLAUDE.md`, `codex/AGENTS.md`, `copilot/copilot-instructions.md`, `pi/AGENTS.md`), and one in `work/` without the personal parts. `make verify` fails if one differs from its parts |
| Skills | `claude/skills/` | Links made by `install.sh`; every agent gets the same list, except the Claude-only ones below |
| Hooks | `claude/hooks/bash-guard.sh`, `done-gate.py` | The same two scripts: Claude's `settings.json`, `codex/hooks.json`, `copilot/hooks.json`, and `pi/extensions/publish-gate.ts` |


Research records from the pi.dev harness and local-model work (status, dated
history, plans, reports and the GitHub Pages presentation) live under
[`research/`](research/README.md). Nothing there is installed.

The local inference routes used by the machine-conditional skills are recorded
in [local-ai-stack.md](local-ai-stack.md): current model ids, throughput and
client rules.

## Install

One command on macOS or Linux. It clones into `~/code` (or updates what is there), installs, and checks
that the hooks run. Run the same command again to update.

```bash
curl -fsSL https://raw.githubusercontent.com/ljammula/agent-configs/main/get.sh | bash
# a work machine
curl -fsSL https://raw.githubusercontent.com/ljammula/agent-configs/main/get.sh | bash -s -- --agents copilot,pi --profile work
```

- Needs git, a working `/usr/bin/python3`, and the CLI of each agent you select (a missing one is reported as `NOT PROVEN`).
- Pi also needs the private `pi-harness-hardening` repo: sign in first with `gh auth login`
  (another `gh` account may stay the active one).
- It never discards local changes: a checkout off `main`, or one it cannot fast-forward, stops it.
- A file of your own where a link should go is kept, listed at the end, and the run exits non-zero.
- Options are `install.sh`'s, below. `--force` deletes the files it replaces.
- With Codex the first run ends unproven until you trust the hooks (below); rerun after.

By hand, from a checkout:

```bash
./install.sh                                    # all four agents, personal profile
./install.sh --agents copilot,pi --profile work # a work machine
./install.sh --force                            # also replace files at a target that are not links to this repo
make check-hooks                                # prove each installed agent runs the hooks
```

- `--agents` and `--profile` are remembered in this clone (`git config agent-configs.*`), so a plain
  `./install.sh` repeats them.
- `--profile work` leaves out, and removes if linked: the accounts, workplace rule and home-stack text,
  Claude's personal settings (hooks stay), Codex's default model, the `ai-stack-local` and
  `project-skill-overlay` pi extensions, and the Claude mods (the personal settings
  enable them). An agent not in `--agents` loses its personal files and is not set up.
- With pi selected, `pi-harness-hardening` must be cloned next to this repo, or the install stops
  before changing anything (the `pi/` links are relative).
- **Codex only:** it skips a new or changed hook until you trust it. Start `codex`, type `/hooks`, trust both.
- If a hook file at a target is not this repo's, the install exits non-zero with `NOT GATED`.

`make check-hooks` runs each selected CLI against a local stand-in model, in a throwaway repo, with your
installed hooks: no login and no tokens. `NOT PROVEN` (CLI missing or not drivable) counts as a failure.

Default models when none is named: Claude Code uses `sonnet` (`claude/settings.json`); Codex uses `gpt-6-luna`,
which `install.sh` writes into `~/.codex/config.toml` on every personal-profile run.

`make verify` checks that the generated files are current and runs the instructions, learn, template,
codex-review, codex-default, done-gate, bash-guard, install, get and model-routing tests; `make verify-pi` runs
the pi extensions' tests.

Rerunning is safe (e.g. after pulling new skills). Skill directories are linked whole, so a skill's
`scripts/` and new files are picked up. Without `--force`, a real file or folder at a target is left alone
and reported as skipped.

## The publish gate

You never ask an agent to use it. Each agent's hook settings name `done-gate.py`, so the app runs it before
every shell command; it acts only when the command publishes.

```text
agent runs: gh pr create
  -> app calls done-gate first
  -> done-gate runs the repo's check
  -> fail: the command is blocked and the agent sees the output
```

Choose per clone, in your own terminal (an agent's attempt to set these is refused):

```bash
git config agent.verify "npm test"   # this repo's check; also opts the repo in
git config agent.trust true          # opt in, using make verify
git config agent.trust false         # leave this repo alone
git config --unset agent.verify      # back to the default check
```

| | |
|---|---|
| Gated repos | `agent.trust` decides; unset, `github.com` repos whose owner is in `DONE_GATE_OWNERS` (default `ljammula`), or any repo with `agent.verify` |
| Check | `agent.verify`, else the first of `scripts/check.sh`, `make verify`, `make check` |
| No check | Blocked in a repo you opted in; allowed, with a note, in one gated only by its owner |
| Gated commands | `gh pr create` (not `--draft`), `gh pr ready`, `gh pr merge`, `git push` to `main`/`master` |
| CI | Where a `pull_request` workflow runs that same check, opening a PR is left to CI |
| Merge | `gh pr merge <number> --squash --match-head-commit <full SHA of the PR's head>`. In a repo with a check, `--auto` and `--admin` are refused, so run those yourself. Run from a clone of the PR's repo. Needs a recorded pass for its head (any worktree), or all PR checks passing (none skipped) in such a repo, or that commit checked out. A fork's code is never run by the gate |
| Time limit | 14 minutes (`DONE_GATE_TIMEOUT`); longer blocks |

It catches habits, not a determined workaround. Not seen: `gh api` (REST or GraphQL), GitHub tools from an MCP
server, aliases, scripts that push, a file tool editing `.git/config`, and any session without these hooks, such as
a cloud one. Nor does it notice a pull request that weakens the check it is judged by; the agent's instructions say
to name such a change when it asks you to merge.

`bash-guard.sh` also runs in all four: it refuses backticks in inline commit or PR text, and a background
command ending in `&`.

In pi, the `external-effects` extension also refuses `git push`, `gh pr create` and `gh release create` unless pi
was started with `PI_ALLOW_EXTERNAL_EFFECTS=git-publish`. `make check-hooks` sets that for its own throwaway run.

## What a repo needs

The skills are installed per machine; each repo supplies its own checks.

Needed in every repo:

| Add | Read by | Watch for |
|---|---|---|
| `make verify`: the one command for every check (or `git config agent.verify`) | `done-check`, the `done-gate` hook | It must exit non-zero on any failure (no `\| tail`, no `\|\| true`) and must really run the tests: Go tests behind a build tag are skipped and the run still passes. A pass must also leave the tree clean, so ignore coverage and build output in git. The hook finds a make target only in `Makefile`, on a line starting `verify:` or `check:` |
| `.claude/skills/verify/SKILL.md` (copy `templates/verify/.claude/`): `make verify` plus any step it does not cover | `done-check`, `live-validation`; Claude and Copilot also list it as a repo skill | Codex does not list it; it reaches it through `done-check`. Do not name a repo skill `done-check` |
| A line naming the command in `AGENTS.md` and `README.md` | Claude, Codex, Copilot | Claude Code skips `AGENTS.md` when a `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` sits in the repo or above it (your `~/.claude/CLAUDE.md` does not count): import it there with `@AGENTS.md` |

Only when you use that skill:

| Skill | The repo also needs |
|---|---|
| `done-check` on a UI change | A preview, integration or golden workflow to render the change |
| `pre-pr-review` | Its invariants and the spec for the change, written down |
| `handoff` | A notes repo, named in `AGENTS.md` or `README.md`, else `~/code/<project>-notes`; without one the handoff stays in chat |
| `live-validation` | A real, disposable target to run against, and the notes repo for the dated record |

In a CI-covered repo the `pull_request` workflow must run the full check, since PRs are left to it. `codex-review` redacts from a per-machine deny list such as
`~/.config/agentic-engineering/leak-words.txt`, so set it up on each machine. A cloud session does not get these skills or hooks by itself: it has what the repo commits, unless its setup
runs `install.sh`.

## Structure

```
agent-configs/
├── instructions/             # Parts of every agent's instruction file, and build.py that writes them
├── work/                     # Generated: instruction files and Claude settings for --profile work
├── get.sh                    # one-command install or update
├── scripts/check-hooks.py    # make check-hooks
├── local-ai-stack.md         # Current local model routes, performance, and client rules
├── research/                  # pi harness and local-model research records (not installed)
├── claude/                    # Claude Code (CLI) — ~/.claude/
│   ├── CLAUDE.md              # Global instructions (generated)
│   ├── settings.json          # Model, plugins, hook config
│   ├── agents/Explore.md      # Haiku search agent, replaces the built-in
│   ├── hooks/
│   │   ├── format-on-edit.sh # PostToolUse hook: gofmt/dart format touched files
│   │   ├── bash-guard.sh     # PreToolUse hook: blocks backticks in inline commit/PR text, bg + trailing &
│   │   ├── complexity-on-edit.sh # PostToolUse hook: reports an edited Go/Python function over 25 decision points (needs gocyclo, ruff)
│   │   ├── usage-check.sh        # SessionStart hook: reports weekly usage and conserve mode
│   │   ├── agent-needs-model.sh  # PreToolUse hook: refuses a subagent call that names no model
│   │   └── done-gate.py          # Shell hook for all four agents: a repo's check must pass before publishing
│   ├── mods/                  # Claude Code mods (hooks modules), installed via the root .claude-plugin/marketplace.json
│   │   ├── agent-configs-guard/ # Blocks edits through a symlink into this repo; names the source path
│   │   ├── commit-guard/      # Requires git commit -F / gh --body-file; blocks a Co-Authored-By: Claude trailer
│   │   └── gh-account-guard/  # push/merge/PR create as ljammula, gh pr review as narsimha-j
│   └── skills/                # The one source of shared skills
│       ├── agent-brief/       # Subagent briefs: model tier, foreground tests, shared resources, result checks
│       ├── before-done/       # Completion gate, installed as done-check for every agent
│       ├── codex-review/      # Adversarial Codex review on a redacted copy, under the shared-plan guard (+ scripts/)
│       ├── domain-modeling/   # Vendored from mattpocock/skills: GLOSSARY.md and ADRs, called by grill-with-docs
│       ├── grill-with-docs/   # Vendored from mattpocock/skills: /grill-with-docs interview that writes the glossary and ADRs
│       ├── grilling/          # Vendored from mattpocock/skills: the interview, a round of questions at a time
│       ├── hallmark/          # Vendored from nutlope/hallmark: design skill for new pages, sloplint (see UPSTREAM.md)
│       ├── handoff/           # Handoff file in the notes repo and a start prompt for a new session
│       ├── karpathy-guidelines/ # Not linked: instructions cover it; source of a learn/ concept
│       ├── live-validation/   # "Done" = a live end-to-end run passed; exit bars, oracles, dated records
│       ├── model-routing/     # Routes implementation, review, log triage, and lookups by budget
│       ├── pre-pr-review/     # Self-review passes before a PR + 2-round post-PR review cap
│       └── reverse-engineer-anything/ # Vendored from morluto/rea: drives the REA MCP server (see UPSTREAM.md)
│
├── codex/                     # OpenAI Codex CLI — ~/.codex/
│   ├── AGENTS.md              # Global instructions (generated)
│   └── hooks.json             # Runs bash-guard and done-gate
│
├── copilot/                   # GitHub Copilot CLI — ~/.copilot/
│   ├── copilot-instructions.md # Global instructions (generated)
│   └── hooks.json             # Runs bash-guard and done-gate
│
└── pi/                        # pi coding agent — ~/.pi/agent/  (see pi/README.md)
    ├── AGENTS.md              # Global instructions, tuned for the local model (96K window)
    ├── settings.json          # Tracked reference; intentionally not linked into ~/.pi/agent/
    ├── extensions/            # pi ships no MCP/plan-mode/todos/web-search; these add them
    │   ├── ai-stack-local.ts       # Resident ai-stack provider (:8080 code + triage)
    │   ├── full-stack-dev.ts       # Generic autonomous plan/chunk/test/debug workflow
    │   ├── karpathy-guardrail.ts   # Appends karpathy rules to every system prompt
    │   ├── format-on-edit.ts       # Port of claude/hooks/format-on-edit.sh to tool_result
    │   ├── publish-gate.ts         # Runs bash-guard and done-gate before pi's bash tool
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
| `claude/CLAUDE.md` (work: `work/claude.md`) | `~/.claude/CLAUDE.md` |
| `claude/settings.json` (work: `work/claude-settings.json`) | `~/.claude/settings.json` |
| `claude/agents/Explore.md` | `~/.claude/agents/Explore.md` |
| `claude/hooks/bash-guard.sh` | `~/.claude/hooks/bash-guard.sh` |
| `claude/hooks/format-on-edit.sh` | `~/.claude/hooks/format-on-edit.sh` |
| `claude/hooks/complexity-on-edit.sh` | `~/.claude/hooks/complexity-on-edit.sh` |
| `claude/hooks/usage-check.sh` | `~/.claude/hooks/usage-check.sh` |
| `claude/hooks/agent-needs-model.sh` | `~/.claude/hooks/agent-needs-model.sh` |
| `claude/hooks/done-gate.py` | `~/.claude/hooks/done-gate.py` |
| `claude/skills/<name>/` (whole dir) | `~/.claude/skills/<name>` |
| `claude/mods/<name>/` | Not linked: `claude plugin install <name>@agent-configs` from the folder marketplace `agent-configs` (this checkout) |
| `claude/hooks/bash-guard.sh`, `done-gate.py` | also `~/.codex/hooks/`, `~/.copilot/hooks/`, `~/.pi/agent/hooks/` |
| `codex/hooks.json` | `~/.codex/hooks.json` |
| `copilot/hooks.json` | `~/.copilot/hooks/agent-configs.json` |
| `codex/AGENTS.md` (work: `work/codex.md`) | `~/.codex/AGENTS.md` |
| `copilot/copilot-instructions.md` (work: `work/copilot.md`) | `~/.copilot/copilot-instructions.md` |
| `pi/AGENTS.md` (work: `work/pi.md`) | `~/.pi/agent/AGENTS.md` |
| `claude/skills/<name>/` for the shared skills | each selected agent's `skills/<name>` |
| `claude/skills/before-done/` | each selected agent's `skills/done-check` |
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
| `pre-pr-review`, `live-validation`, `agent-brief`, `handoff`, `hallmark`, `grill-with-docs`, `grilling`, `domain-modeling` | All four | `claude/skills/` |
| `done-check` | All four | `claude/skills/before-done` (copied from pi-harness-hardening `e81677d`; also the `learn/` concept's source) |
| `model-routing`, `codex-review`, `reverse-engineer-anything` | Claude | `claude/skills/` |
| `docs-verify`, `tdd`, `diagnosing-bugs`, `resolving-merge-conflicts`, `wiring-verify` | pi | `pi/skills/` |

Of mattpocock/skills, only `grill-with-docs` and the two skills it calls
(`grilling`, `domain-modeling`) are vendored here (see each UPSTREAM.md). The
`mattpocock-skills@claude-plugins-official` plugin is off: its other skills
(`tdd`, `implement`, `to-spec`, `code-review`, `handoff` and more) overlap
this repo's skills and CLAUDE.md.

`install.sh` unlinks `RETIRED_SKILLS` (removed from this repo) from machines
that still hold their links. A skill that depends on one app's architecture,
commands or accounts belongs in that app's repository, not here. Each direct
child of an agent's `skills/` directory is one skill containing `SKILL.md`.

### done-check
Completion gate before reporting a task done: the repository's own `verify` or
`before-done` skill, diff review, lint, format, tests, CI status and review
threads. It lives in `claude/skills/before-done` but installs as `done-check`,
because a personal skill hides a repository skill of the same name.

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

### hallmark
Third-party design skill vendored from [nutlope/hallmark](https://github.com/nutlope/hallmark) (MIT) at the commit in
`UPSTREAM.md`. Runs when asked to build a new page or site, or when named
(`/hallmark redesign <path>`, `/hallmark audit <path>`): a floor of hard rules, a dealt theme, and `scripts/sloplint.mjs`
(static lint; `--render` needs Puppeteer and Chrome). Image generation is off unless `TOGETHER_API_KEY` is set. The
edit-time lint hook (`scripts/install-hook.mjs`) is not installed. To update, re-audit and copy the payload listed in
`UPSTREAM.md`.

### reverse-engineer-anything
Third-party skill vendored from [morluto/rea](https://github.com/morluto/rea) (MIT) at the commit in `UPSTREAM.md`, after a prompt-injection/exfiltration audit. Routes reverse-engineering targets (native binaries, JS/Electron, .NET, APKs, captures) to REA's MCP tools. Needs the REA MCP server registered: `claude mcp add --scope user rea -- node ~/code/rea/scripts/rea.mjs mcp`. To update, re-audit the new `.agents/skills/reverse-engineer-anything/` and copy it over.

## Auditing third-party skills

An installed `SKILL.md` becomes part of the assistant's context, so audit it and
its scripts for prompt injection and exfiltration first. Popularity is not a
trust signal.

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
