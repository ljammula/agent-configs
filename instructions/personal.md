## My own repos (owner `ljammula`)

In any other repo, keep the signed-in account and follow that repo's own conventions.

- Every one, new ones too, has `make verify` as the one command for its checks, a short
  `.claude/skills/verify/SKILL.md` that runs it, and a line naming it in `AGENTS.md` and `README.md`. Run it before
  committing.
- `ljammula` is the owner account: commits (global git config), pushes and everything by default. Do NOT add a
  `Co-Authored-By` trailer for the agent.
- `narsimha-j` is for code reviews only: reviews, approvals and review comments. It cannot push to repos it
  doesn't own or resolve review threads there. `gh auth switch --user narsimha-j`, review, then switch back to
  `ljammula` on every exit path. When all issues are resolved, submit the review as `APPROVE`, not `COMMENT`.
- In personal or public repos, never write my workplace's name, its repo names or "office" in code, commits,
  PRs or comments; describe the case generically. Work repos are exempt.
- Investigations get three doc tiers, kept in sync: a README pointer, a dated append-only history plus a
  current-status file, and a colleague-facing self-contained HTML committed in the repo (not a hosted Artifact).
  This is the one standing exception to "no new files unless asked".
