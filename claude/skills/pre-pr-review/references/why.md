# Why the pre-pr-review rules exist

The incidents behind the rules in `../SKILL.md`. Read this before removing or loosening one.

- software-factory PR #33: four post-PR rounds; two of them fixed bugs that the
  previous round's own fix introduced (a reused Temporal `GetVersion` id).
- PR #42: five rounds of P1s, all in untouched adjacent code, missed because
  every local review after round 1 was delta-only.
- PR #61: one `/code-review --level high` pass missed two P1s in a new
  mechanism — a worker could forge the relay's spend log line and inflate the
  log unboundedly. `/code-review` is the best available pass, not a Codex
  equivalent; step 4 is what closes that gap.
- PR #52 review swarm (2026-09-05): a sandbox identity check ran only in the
  CLI, never in the daemon that executes; a `uid != 0 && gid != 0` guard
  rejected valid users; resource-limit defaults copied across six sites
  drifted twice.
- PR #23 ran seven Codex App rounds, and PR #133 four, mostly on the previous
  round's fixes. That is where the two-round cap comes from.
- buildgate #303 (2026-09-27): after a rebase, the merge check was
  `go test ./... | grep FAIL | head -12`; the real `internal/sandbox` failure
  was past line 12 behind doctor-output "FAIL" rows, and `main` stayed red
  until hotfix #304. Same session: two `high` rounds on every PR cost
  100k-170k tokens each, including test-only and doc PRs where a Sonnet
  review found the same issues — hence review sized by risk.
