# Why the agent-brief rules exist

The incidents behind the rules in `../SKILL.md`. Read this before removing or loosening one.

- 2026-09-11: five Sonnet agents stalled 15-25 min each waiting on background
  test monitors. Later briefs carried the foreground rule and stalled less,
  but on 2026-09-26 an agent with the rule verbatim still went idle
  "waiting on its own background work" with a dirty, uncommitted worktree.
- 2026-09-22: two parallel agents each drove a live run against the
  single-instance local model at once; caught only because the user asked.
- Sonnet-tier review passes caught a self-referential hash bug and a
  locale-dependent ordering bug in one session — the reason trust-boundary and
  correctness-critical review stays on the main tier.
- 2026-09-27 (buildgate, ten PRs): implementation agents used 200k-950k
  tokens each and reviews 100k-170k per round; about half of agent spend was
  fix rounds from briefs that described the design imprecisely. A read-only
  design pass before the brief caught three plan errors for the price of one
  review. Four parallel agents caused load flakes and a rebase that broke
  `main`; Codex output needed a second pass every time.
