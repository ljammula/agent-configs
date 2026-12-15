---
name: model-routing
description: >
  Choose the model and tool for implementation, code review, log triage, and
  factual lookups while conserving the Claude subscription. Load before
  delegating implementation or review, before triaging a long log, and when
  the session-start note says conserve mode is on.
---

# Model routing

Choose the tool for each job so the Claude subscription lasts until its weekly
reset, Thursday at 5 PM America/Chicago.

| Job | First | Fallback | Billed to |
|---|---|---|---|
| Implementation and fixes from a decided brief, weekly usage ≤ 80% | Sonnet subagent from an `agent-brief` | Codex (`codex-implement`) | Subscription |
| Implementation and fixes from a decided brief, weekly usage > 80% | Codex (`codex-implement`) | Sonnet subagent from an `agent-brief` (below 84% only; in conserve mode stop and tell the user) | Codex plan |
| Review of a routine diff, weekly usage ≤ 80% | Sonnet review subagent | `codex-review` | Subscription |
| Review of a routine diff, weekly usage > 80% | `codex-review` | `claude-review` | Codex, then API credits |
| Long test/e2e/integration log triage | grep for the failure, then read only the matching ranges | — | Free |
| Quick factual lookups | SearXNG (`local-search`) | WebSearch | Free |
| Workflow determinism, trust-boundary reviews and verdicts, design, triage of findings, merges | Main session | — | Subscription |

## Claude models within the subscription

Defaults in `claude/settings.json` and `claude/agents/`:

| Where | Model | Set by |
|---|---|---|
| Main session | Opus (no `model` set; `opusplan` would mean Sonnet outside plan mode, which bypass-mode sessions rarely enter) | — |
| Subagents | Named on every Agent call: a PreToolUse hook refuses an omission, except `Explore` (Haiku) and `fork` (the parent's model); the env value is Sonnet for any path the hook does not cover | `~/.claude/hooks/agent-needs-model.sh`, `env.CLAUDE_CODE_SUBAGENT_MODEL` |
| `Explore` searches | Haiku | `claude/agents/Explore.md` (replaces the built-in) |

- Switch the main session with `/model`: Sonnet for status checks, PR chores and
  test runs; Opus for diagnosis, design and judging findings.
- Pass `model: "opus"` to an Agent call only after a Sonnet attempt failed on a
  followed brief, or for work that needs cross-service judgement.

## Conserve mode

Conserve mode is ON when weekly "all models" usage is at least 84% before the
reset. The SessionStart hook reports the current usage and mode.

When ON:

- Do not use Agent subagents or `/code-review` rounds from the main session.
- Route every delegate through the scripts below.
- Read diffs in targeted hunks.
- Tell the user conserve mode is on and which tool handles each job.

When OFF, the table still applies; Agent subagents and `/code-review` are
allowed.

## Rules

- Probe each tool with a known-answer prompt before relying on it. Check both
  the exit status and the answer.
- For Codex, use `codex exec --sandbox read-only "Reply exactly CODEX_OK and 2+2"`
  and require `CODEX_OK 4`. Probe `claude-review` with
  that same planted-bug contract and prompt before relying on the reviewer.
- If Codex is out of budget, use the table's fallback and tell the user.
- The local Qwen model (`:8080`, `qwen-triage`) is paused: don't use it for
  review, triage or edits until the user turns it back on.
- Treat every reviewer finding as a claim to verify against the code.
- Run at most two review rounds. Give reviewers the contract and diff, never
  the author's conclusion.
- Weekly usage is the "all models" figure the SessionStart hook reports. Codex
  goes first only above 80%: below that, Sonnet subagents can run the live
  checks (servers, ports, the dev environment) that Codex's sandbox cannot.
- Workflow-determinism and trust-boundary verdicts stay with the main session.

## Scripts

Run scripts from the installed skill or this checkout:

| Script | Usage |
|---|---|
| `bin/codex-implement` | `codex-implement <worktree> <brief-file> <report-file>` |
| `bin/codex-review` | `codex-review <worktree> <label> <contract-file>... <out-file> [--round 1|2]` |
| `bin/claude-review` | `claude-review <worktree> <label> <contract-file>... <out-file>` |
| `bin/usage-check` | `usage-check` |

`codex-review` and `claude-review` save the diff beside the report as
`<out-file>.diff`. Claude review requires the API key in
`~/.config/anthropic/api_key`; it refuses to run without it rather than charge
the subscription.

## Flow

```text
decided implementation brief -> weekly usage <= 80%: Sonnet subagent
                             -> weekly usage >  80%: Codex
                                (Sonnet subagent if Codex is unavailable)
                             -> verify diff and checks

diff -> weekly usage <= 80%: Sonnet review subagent
     -> weekly usage >  80%: Codex review
        (Claude API review if Codex is unavailable)

long log -> grep for the failure -> read the matching ranges
quick fact -> SearXNG -> WebSearch if unavailable
workflow, design, trust, merge -> main session
```
