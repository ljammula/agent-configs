---
name: pre-pr-review
description: >
  Self-review a change before creating or pushing a PR, and cap post-PR review
  rounds. Use before `gh pr create` or the first push of any non-trivial change,
  and when reacting to PR review comments.
---

# Pre-PR review

Goal: the first push is already correct. Every post-PR review round that finds a
real bug is a gap in this process, not the normal path. Evidence behind each step
is in [references/why.md](references/why.md).

## Steps

1. **Diff pass, sized by risk.** Give a reviewer the ticket or the user's own
   words, copied word for word, then the diff (or document) and any other
   contract it must meet (spec, invariants, sources), never your own summary,
   conclusion or reasoning: a reviewer handed the author's claim tends to
   confirm it. Say that "no findings" is a valid answer. Fix every finding with
   a concrete failure scenario.

   **Ticket check**, by the same reviewer in the same round. Before the diff, it
   lists what the ticket asks for. Then it maps each item to a test that fails
   with the change reverted, or to a real run; anything else is unproven. If it
   cannot run commands, run what it names yourself, in a scratch worktree. Give
   it the brief from a file: a quoted ticket can hold backticks or `$(...)`.

   The PR body has the quoted ticket, then that list as "Done means", each item
   with its proof. Say plainly, there and in your report, what is unproven or
   ambiguous, or that there was no ticket. Cut secrets, and anything private that
   the PR's readers should not see, from the quote and mark the cut. For a trivial
   change (typo, comment), the quote and one line of proof are enough.

   | Change | Reviewer |
   |---|---|
   | Trust-boundary or correctness-critical (credentials, sandbox/relay, gates, state machines, workflow determinism) | The strongest model, with a fresh context, never the session that wrote the code |
   | Routine (wiring, tests, docs, deletions, UI) | One mid-tier review, with a brief: the checks to make, file:line and failure scenario per finding, a word cap |

   | Agent | How |
   |---|---|
   | Claude Code | Fresh subagent (`model: "opus"` or `"sonnet"`), or in conserve mode the script `model-routing` names, with the ticket as a contract file. `/code-review` takes no ticket, so it is only an extra |
   | Copilot CLI | `/review` with the brief, then `/rubber-duck` unless the change is routine |
   | Codex | `codex exec -m gpt-6.1-terra --sandbox read-only - < <brief file>`, when budget allows (`codex review --base` takes no ticket) |
   | Pi | A fresh `pi -p` on a cloud model stronger than yours, if one is configured |
2. **Subsystem pass.** When the change wires into existing code, review the
   touched files *as they now stand*, not just the diff. A delta-only review
   cannot find a bug in adjacent code nobody touched this time. Done when
   every function the change calls into or is called from has been read.
3. **Invariant pass.** For each invariant the codebase already documents
   (replay determinism, crash-safety ordering, fail-closed gates, versioning
   markers), re-derive it from first principles for *this* edit. "Looks like
   the existing pattern" is how the bugs got in.
4. **Untrusted-actor pass** — only when the change adds a mechanism an
   untrusted party can influence (sandboxed worker, API caller, uploaded
   content, anything the project's trust model treats as adversarial). Per
   mechanism, not per diff, ask:
   - What does the actor control on this exact path?
   - Can its legitimately echoed data (a request path, header, filename,
     free text) collide with the trusted signal's format? Mark the trusted
     signal unforgeably (e.g. a per-run nonce the actor never sees).
   - Can it inflate the volume the trusted reader processes (logs, responses,
     uploads) at the moment that reader consumes it? Bound it.
   - On a read/parse error, does the path fail closed?
   - Is the check enforced at *every* entry point that reaches the guarded
     action (CLI, daemon, API, scheduled job), not only the one you edited?
   - Read each boolean in an identity/permission guard aloud (`&&` vs `||`).
   - Is the same validation, default, or constant copied at more than two
     sites? Collapse it; partial updates to copies have shipped real gaps.
5. **Fix-regression pass.** Re-read your own fixes hunting one thing: did the
   fix for A introduce B.
6. **Verdict by exit status.** Rebase on the latest main, run the full suite
   with output saved to a file, and require exit 0, or prove each failure is
   pre-existing or flaky (it also fails the same way on the base branch; rerun
   there if it is intermittent). Never judge from a `head`-truncated
   grep: test output is full of failure-looking lines, and the real
   `FAIL <package>` line can fall past the cut.
7. **Trust check on automated verdicts.** A clean result from an LLM
   reviewer, second tool, or CI job counts only if it demonstrably ran on the
   current diff and produced real output. Reasoning-budget exhaustion or a
   quota notice looks exactly like "no issues"; when in doubt, probe the
   reviewer with a known-answer prompt through the same pipeline.
8. Push only when steps 1-7 are clean.

## Triage rule

Spend fix effort on correctness bugs (state machine, races, data integrity,
security boundaries) and usability bugs (the user can't tell what happened, an
action does the wrong thing). A finding with no realistic trigger gets a minimal
mitigation or a follow-up note. Cosmetic findings get a quick fix and never
drive another round.

## Review rounds

- **One round by default.** A small fix stops there: fix, rerun the tests.
  Security, money, data or large changes get a second round, whatever round 1
  found; re-check the fixes in it. **Two rounds maximum**, stated to the
  reviewer up front. After round 2 the PR is ready: merge it if the user asked for or granted
  the merge, otherwise report it ready. Anything later becomes a follow-up item.
- In Claude Code, `model-routing` says who reviews the change and which fallback to use.
- The Codex budget is often gone: never wait on the Codex GitHub App or block a
  merge on it. When it reviews the repo (not the `codex-review` skill, which
  runs once per change), put this in the PR body: "Review budget — Round 1 of 2.
  Two rounds maximum; nothing is triaged into a third. Report every real,
  high-confidence finding now — correctness, integration seams with existing
  flows, and adversarial cases — not just the top one." After fixes,
  `@codex review` with: "Round 2 of 2 (final): re-check the fixes and anything
  you deferred; this is the last pass before merge."
- The App re-reviews on every push, so the cap only holds if you stop reacting
  after round 2.

## Gotchas

- A delta-only review misses bugs in untouched adjacent code.
- A fix for one round's finding is where the next round's bug usually comes from.
- A guard enforced in the CLI may be missing from the daemon that actually executes.
- Never judge a suite from a `head`-truncated grep: the real `FAIL <package>` line can fall past the cut.

The incidents behind these: [references/why.md](references/why.md).
