---
name: codex-review
description: >
  Adversarial Codex review of a finished change against written claims, on a
  redacted copy, under the shared-plan guard. Use before calling a non-trivial
  change done when a project rule or the user asks for a Codex review; one pass.
---

# Codex review

Codex reads a redacted copy of the change and tries to break claims you wrote
down. It runs on the ChatGPT plan that other projects share, so every run goes
through `scripts/codex-guard.sh`. This is one input to `pre-pr-review`, not a
replacement for it.

## Steps

1. **Plan check.** The guard reads the plan from the Codex app server
   (`scripts/plan-usage.py`, `account/rateLimits/read`, costs no usage; rollout
   files no longer carry the numbers). It refuses to start when another
   `codex exec` is running, when the 5-hour window is at 40% or more, when the
   plan says usage is not allowed, or when the reading fails; it stops the job
   at 80%. To see the number without starting anything:
   `python3 -I ~/.claude/skills/codex-review/scripts/plan-usage.py`. A project
   may set a start window (e.g. off-peak hours); honour it. The same guard wraps
   any Codex batch: `codex-guard.sh -- scripts/measure-codex.sh ...`.
2. **Review copy.** `git archive <ref> | tar -x -C <scratch>/review-copy`
   (no `.git`, no untracked files). Redact the owner's name, emails, hostnames
   and private repo names (`LICENSE`, `README.md`, configs); use the project's
   deny list when it has one (e.g. `~/.config/agentic-engineering/leak-words.txt`).
   Grep the copy for each term before sending it.
3. **Claims prompt**, saved to a file:
   - "You are an adversarial reviewer. Break the claims below. For each, give a
     concrete failing input or scenario (file, input, expected vs actual), or
     say `holds` with what you tried. Read the code; do not trust comments. Do
     not modify files."
   - Numbered, falsifiable claims about behaviour (exit codes, outputs, edge
     cases, tests that would fail on regression). Never your design reasoning or
     why you believe a claim holds: a reviewer handed the reasoning confirms it.
   - "Report as a table: claim, verdict, evidence, suggested fix. Under 600 words."
4. **Run, read-only, guarded:**

   ```text
   ~/.claude/skills/codex-review/scripts/codex-guard.sh -- \
     codex exec --skip-git-repo-check -s read-only -C <copy> -o <out.md> - < <prompt>
   ```

   Pipe the prompt on stdin; as an argument `codex exec` hangs waiting for
   input. Exit 2 means the guard refused or stopped it: report that, never
   "no findings".
5. **Trust check.** The output must answer every claim. A quota notice, an
   empty table or a truncated answer is not a pass (`pre-pr-review` step 7).
6. **Reproduce and triage.** Reproduce each `broken` verdict on the live code
   before fixing it; Codex findings are often overstated or about code the
   change never touched. Record each as accepted (fixed, with the test that
   now covers it) or rejected (with the reason) where the project keeps
   review records (`REVIEWS.md`, the PR body, the notes repo).

## Do not

- Run a second pass on the same change, or two Codex jobs at once.
- Review the live checkout, or a copy with `.git` or unredacted names.
- Let Codex edit files (`-s read-only` always).
- Use `openai/codex-plugin-cc`'s `/codex:adversarial-review` for this: it reads
  the live checkout, with no redaction and no plan guard.

## Why

- 2026-12-03 (track 2, P0): of 4 Codex findings, 2 were real, 1 overstated a
  crash that does not happen, 1 was about behaviour the change never touched.
- 2026-12-04: the shared plan went 55% to 98% in an hour with no job of ours
  running; a run started at 44% was stopped. Hence the start and stop limits.
