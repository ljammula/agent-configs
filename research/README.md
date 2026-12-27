# research

Records of the pi.dev harness and local-model (Qwen) investigations, moved
out of the repo root on 2026-12-18. None of it is installed by `install.sh`.

- [index.html](index.html): the colleague-facing presentation (GitHub Pages)
- [pi-harness-validation-status.md](pi-harness-validation-status.md): what is adopted and why
- [pi-harness-history.md](pi-harness-history.md): the dated investigation log
- `plans/`, `history/`, `reports/`: plans, dated snapshots, HTML reports
- [local-ai-stack-history.md](local-ai-stack-history.md): older local model route records

Eval output under `pi/evals/` is no longer tracked. Links to it from these
files resolve in the repo at commit `0ece4b6`.

## Documentation map

Three kinds of `.md` file live in this folder, and they're not redundant with
each other even where they cover the same extensions or the same runs --
each answers a different question:

- **Living status** — updated in place, always describes the current
  state. [pi-harness-validation-status.md](pi-harness-validation-status.md)
  (what's adopted vs. not, per extension, with real trial counts) and
  `local-ai-stack.md` at the repo root (current local model routes,
  performance, client rules) are the two files to read for "is X actually
  working right now."
- **Plans** (`plans/*.md`, plus [pi/todo-app-hardening-plan.md](../pi/todo-app-hardening-plan.md)) —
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
