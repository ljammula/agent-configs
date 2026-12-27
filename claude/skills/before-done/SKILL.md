---
name: done-check
description: Run before claiming any code, UI, feature, bug fix, refactor, git publication, or CI task is complete, in every repository. It also runs the repository's own before-done or verify skill. Do not infer success from intent or a narrow check.
---

# Done check

Do not claim completion until current evidence covers the actual request.

1. **The repository's own skills come first.** If it has `.claude/skills/before-done/` or `.claude/skills/verify/`, run each one and follow it. They name the exact commands; this skill adds to them and never weakens them.
2. Read repository instructions and locate the canonical broad check: what the repo's instructions name, then `./scripts/check.sh`, `make verify`, the CI runner's commands, or conservative manifest defaults.
3. Run it on the final diff, plus focused tests for the changed area that it does not cover. A result from before the last edit, a truncated log, or an exit status hidden by a pipe or fallback does not count. A check that could not run is not a pass, and for a behaviour change neither is one that ran no tests or skipped the changed code.
4. Re-read the task or spec and map every explicit requirement to direct evidence. If nothing states what the changed behaviour should do, write it in one line from the task wording, names, callers, docs and the code before the change, never from what the new code does, which is not evidence of what was asked (a new function's name and docstring count). State that line in the report as an assumption, and run the edge inputs that apply (empty, zero, boundary, error path). If the old behaviour changed and nothing calls for it, do not revert it or assume it was intended: report `NOT DONE: unexplained behaviour change` and name it. Fix any other contradiction and rerun; report `NOT DONE` if one remains or you cannot derive that line. Check adjacent flows affected by the same interfaces or state, and any parallel copies of the changed logic (real and fake, platform variants, entry points); name those you could not run.
5. For UI changes, inspect the rendered result and run the repository's preview, integration or golden workflow. Check for duplicate actions and hardcoded user-facing strings.
6. For git, PR, CI, or review actions, inspect the actual current external state and return exact commit, PR, run and thread evidence. Helpers in this skill's `scripts/`: `verify-git.sh`, `check-ci.sh <owner/repo> [branch]`, `check-threads.sh <owner> <repo> <pr>`.
7. Only while the user has the local model turned on: `scripts/local-review.sh` may give a blind second opinion. It is something to investigate, never authority over a deterministic failure.
8. If any required check fails or is unavailable, report that exact gap and keep working when a safe corrective action remains. Call a failure pre-existing or flaky only with proof: it also fails the same way on the base branch (rerun there if it is intermittent).

`<skill-dir>` is this skill's folder: `done-check` under `~/.claude/skills/`, `~/.codex/skills/` or
`~/.copilot/skills/`.

## Gotchas

- This skill is deliberately not called `before-done`: a personal skill replaces a repository skill of the same name, which silently drops the repository's own gate.
