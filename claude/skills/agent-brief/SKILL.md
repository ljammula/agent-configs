---
name: agent-brief
description: >
  Write the brief for a subagent and pick its model tier. Use before delegating
  implementation, debugging, validation, or review to a subagent or task, and
  when a delegated agent goes idle without finishing.
---

# Agent brief

## Model tier

Name it on every delegation. In Claude Code, `model-routing` has the ids,
prices and fallbacks.

| Work | Tier |
|---|---|
| Searches, mechanical edits against a known list, log summaries, status polling | cheapest capable (e.g. Haiku) |
| Implementation from a decided design; "reproduce → read log → patch → rebuild → rerun" loops; routine review (wiring, tests, docs, deletions, UI) | mid-tier (e.g. Sonnet) |
| Design, review of trust-boundary or correctness-critical code (credentials, sandbox/relay, gates, workflow determinism), merge-conflict resolution, final PR judgement | strongest (e.g. Opus); never downgrade |

## Brief contents

A brief is complete when a fresh agent could finish without asking a question:

1. **Goal and done criterion** — the observable state that means finished
   (tests green, file X contains Y, command Z exits 0), plus "commit on your
   branch and report the SHA".
2. **Decided design** — files to touch, interfaces, what is out of scope.
   Check the design (a read-only design pass) before writing the brief: most
   fix rounds come from a brief that describes the design imprecisely. In a
   large file, name the exact functions and line ranges instead of letting
   the agent explore it.
3. **Exact commands** — build, test, reproduce, with paths. End the brief
   with the literal verify command and "stop only when it passes". Tell the
   agent to derive domain facts (key names, config fields, API shapes) from
   the source by grep, not from memory. Iterate with targeted tests
   (`go test -run <pattern>` or equivalent); run the full suite once before
   committing and the slow or race variant once before merge. Judge a run by
   its exit status, never by a `head`-truncated grep of its output.
4. **Foreground rule**, verbatim: "Run tests and any long command in the
   FOREGROUND with a 600000 ms timeout (or the tool's longest); do not use a
   background monitor. To wait on external state, use a foreground `until`
   loop with `sleep`."
5. **Shared resources** — name any single-instance resource the agent will hit
   (a local model server, a device, a port, a database) and say whether it may
   use it now or must wait its turn.
6. **Report format** — SHA, files changed, test result lines, deviations from
   the brief. No narrative: the report lands in the orchestrator's context.

A review brief replaces 1–3 with the artifact, the contract it must meet
(spec, invariants, sources to check against) and the checks to make. It never
states the author's conclusion or reasoning: a reviewer handed the claim tends
to confirm it. A consult or review brief also asks for capped output and passes
the diff, not "read the repo".

## Checking the result

"Tests pass" is the agent's claim, not proof the work happened. Before
accepting delegated work:

- The files the brief named actually changed and contain the new code (the
  function, key, or route by name). A stalled agent can leave only scaffolding
  while pre-existing tests still pass.
- The diff stays inside the brief's scope; unrelated files riding along get
  reverted or explained.
- "Diagnosed but not fixed" is a failed task, not partial credit.
- New tests assert against an independently known expected value, not a value
  the same change just computed.

## Delegating to Codex CLI

In Claude Code, `model-routing` says when, through its `codex-implement` script.
Elsewhere, only when the user asks: confirm budget first, then
`codex exec -C <dir> --sandbox workspace-write` with a self-contained brief.
Codex cannot commit in a git worktree because `.git` is outside its
`workspace-write` root; read its diff and rerun the tests yourself.

## Running several agents

- Serialise agents that share a single-instance resource: spawn the next one
  only after the previous finishes. Parallel Agent calls each start their own
  process, so a one-at-a-time rule written for sequential jobs does not cover
  them. To pause one mid-flight, pause the thing actually making the calls
  (e.g. `docker pause <container>`), not only the host process.
- Run 2-3 agents at a time on disjoint files. More than that caused CPU
  contention (timing-sensitive tests flake) and rebase conflicts on shared
  files. Merge each as soon as it is green so rebase distance stays short.
- Don't route reviews through a single-instance local model: one round takes
  20+ minutes and reviews queue behind each other.
- Each implementation agent works in its own worktree and branch. After its
  PR is merged (`gh pr view <n> --json state` shows `MERGED`), remove it with
  `git worktree remove <path>` and `git branch -D <branch>` (a squash merge
  never makes the branch an ancestor of main, so `-d` refuses). The auto-mode
  classifier blocks *bulk* removal; hand the user a ready `! ...` command for
  that.
- Merge from the main checkout. `gh pr merge --delete-branch` inside a worktree
  fails at local cleanup because `main` is checked out elsewhere.

## Stall recovery

An idle message saying it is "waiting for the monitor/background task" is a
stall (Copilot: see `/tasks`). Check whether the command is still running (`ps aux | grep '[g]o test'`
or equivalent). If nothing is running and the worktree is dirty, send the exact
foreground command to run next.

The foreground rule lowers the odds of a stall; it does not prevent one. An
agent's "finished" notice is a claim too: before trusting a report, confirm
the branch has a commit and the worktree is clean.

## Gotchas

- Agents stall waiting on background monitors, even with the foreground rule in the brief.
- Two agents driving one single-instance resource at once corrupt each other's run.
- Most fix rounds come from a brief that described the design imprecisely; a read-only design pass is cheaper.

The incidents behind these: [references/why.md](references/why.md).
