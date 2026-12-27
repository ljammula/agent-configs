---
name: model-routing
description: >
  Choose the cheapest model and tool that can do the job: implementation, code
  review, second opinions, searches, mechanical edits, log triage and lookups.
  Load before any subagent call or delegation, before recommending on a real
  decision, before triaging a long log, when asked to cut token or model cost,
  and when the session-start note says conserve mode is on.
---

# Model routing

Choose the tool for each job so the Claude subscription lasts until its weekly
reset, Thursday at 5 PM America/Chicago. "Fallback" means the first tool is
unavailable or out of budget, not that it failed.

| Job | First | Fallback | Billed to |
|---|---|---|---|
| Implementation and fixes from a decided brief, weekly usage ≤ 80% | Sonnet subagent from an `agent-brief` | Codex (`codex-implement`) | Subscription |
| Implementation and fixes from a decided brief, weekly usage > 80% | Codex (`codex-implement`) | Sonnet subagent from an `agent-brief` (below 84% only; in conserve mode stop and tell the user) | Codex plan |
| Review of a routine diff, weekly usage ≤ 80% | Sonnet review subagent | `codex-review` | Subscription |
| Review of a routine diff, weekly usage > 80% | `codex-review` | `claude-review` | Codex, then API credits |
| Review of trust-boundary or correctness-critical code (credentials, sandbox, gates, merges), any size | Fresh `opus` subagent that did not write the change | Conserve mode: `codex-review`, plus the main session, started on Opus, reads the diff itself | Subscription |
| Second opinion on a real decision (merge or not, which build, a design fork) | Subagent with `model: "fable"`; say where it disagrees. Skip for small choices | In conserve mode, or where Fable needs usage credits, skip it and say so | Subscription (Fable uses the limits faster) |
| Searches and mechanical edits against a known list | Haiku subagent (`Explore` for searches) | Main session | Subscription |
| Long test/e2e/integration log triage | grep for the failure, then read only the matching ranges | — | Free |
| Quick factual lookups | SearXNG (`local-search`) | WebSearch | Free |
| Workflow determinism, design, triage of findings, trust-boundary verdicts, merges | An `opus` subagent, or a main session started with `claude --model opus` | Conserve mode: ask the user to start one | Subscription |

## Cheapest model that can do the job

Start with the lowest tier in the table that fits the work. Move up one tier (a
new Agent call with that model) only after the cheaper one failed a check on a
brief it followed, or when the work needs judgement across services. A wait or a
fixed script needs no model at all.

| Tier | Price per million tokens, input / output | Give it |
|---|---|---|
| Haiku 5.5 (`haiku`) | $0.10 / $0.50 (five times that above 100K-token prompts) | Searches (`Explore`), mechanical edits against a known list (docs, claims tables, plans, renames, deletions), summarising a log that grep cannot narrow, status polling, classification and extraction |
| Sonnet 5.6 (`sonnet`) | $2 / $10 | Implementation from a decided design; "reproduce → read log → patch → rebuild → rerun" loops; routine review of wiring, tests, docs, deletions and UI |
| Opus 5.6 (`opus`) | $4 / $20 | Design passes (read-only, one phase ahead), diagnosis, review of trust-boundary or correctness-critical code (credentials, sandbox/relay, gates, workflow determinism), merge-conflict resolution, final PR judgement, merges. Never downgrade these |
| Fable 5.2 (`fable`) | $8 / $40 | One capped second opinion on a real decision, nothing else |

API list prices from
<https://platform.claude.com/docs/en/about-claude/pricing>, checked 2026-12-26.
On a subscription, read them as how much faster one tier uses the limits than
another, not as a bill. Where `/model` shows "Requires usage credits" on Fable,
a Fable subagent is billed on top of the plan (and `-p` runs don't ask first):
skip the second opinion and say so.

Where the model is set:

| Where | Model | Set by |
|---|---|---|
| Main session | Sonnet, unless `/model` or `--model` says otherwise | `model` in `claude/settings.json` |
| Codex, no model named | `gpt-6-luna`; `codex-review` names `gpt-6.1-terra` | `codex/set-default-model.sh`, run by `install.sh` |
| Subagents | Named on every Agent call: a PreToolUse hook refuses an omission, except `Explore` (Haiku) and `fork` (the parent's model); the env value is Sonnet for any path the hook does not cover | `~/.claude/hooks/agent-needs-model.sh`, `env.CLAUDE_CODE_SUBAGENT_MODEL` |
| `Explore` searches | Haiku | `claude/agents/Explore.md` (replaces the built-in) |

- For a session of diagnosis, design or judging findings, start it with
  `claude --model opus`, or open `/model` and press `s` on Opus (this session only).
  `/model <name>` saves the pick as the default in the tracked settings file.
- Keep a Haiku brief and its reading under 100K tokens; past that its price is
  five times higher.
- A subagent on another model does not inherit the session's `/effort`. Leave
  the default unless a result shows the job needed more.
- The main session writes the brief, integrates and merges. Cheaper tiers do the
  iteration and routine review. On Sonnet, take design, trust-boundary verdicts and
  merge judgement from an `opus` subagent.

## Conserve mode

Conserve mode is ON when weekly "all models" usage is at least 84% before the
reset. The SessionStart hook reports the current usage and mode.

When ON:

- Do not use Sonnet or Opus subagents or `/code-review` rounds from the main
  session. Haiku subagents stay: they cost a small fraction of doing the same
  search or edit in the main session.
- Route every other delegate through the scripts below.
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
- Every code change gets an adversarial review by a reviewer that did not write
  it. Give reviewers the contract and diff, never the author's conclusion.
- A small fix gets one round: fix, rerun the tests, done. Security, money, data
  or large changes get a second look. Never more than two rounds.
- Weekly usage is the "all models" figure the SessionStart hook reports. Codex
  goes first only above 80%: below that, Sonnet subagents can run the live
  checks (servers, ports, the dev environment) that Codex's sandbox cannot.
- The reviewer finds; Opus (the main session or its `opus`
  subagent) gives the workflow-determinism and trust-boundary verdicts.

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
                                (Sonnet subagent if Codex is unavailable, below 84%)
                             -> verify diff and checks

diff -> weekly usage <= 80%: Sonnet review subagent
     -> weekly usage >  80%: Codex review
        (Claude API review if Codex is unavailable)

trust-boundary diff -> fresh Opus subagent -> Opus triages
real decision -> Fable subagent -> main session decides and names the disagreement
long log -> grep for the failure -> read the matching ranges
quick fact -> SearXNG -> WebSearch if unavailable
workflow, design, verdicts, merge -> Opus: main session or an opus subagent
```
