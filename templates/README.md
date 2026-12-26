# Templates

Files to copy into a project, not installed by `install.sh`.

| Path | What | Used by |
|---|---|---|
| `AGENTS.md` | Skeleton of a repo's agent guide: commands, layout, rules, tests | `repo-context` concept |
| `verify/.claude/` | The `verify` skill every repo gets; copy `.claude/` into the project root and add a `verify` target to its `Makefile` | the `make verify` standard |
| `guard-effects/.claude/` | A project hook that blocks commands with effects outside the machine (push, publish, remote shells, HTTP writes to non-local hosts, piping a download into a shell); copy `.claude/` into the project root | `guard-effects` concept |

The agentic-engineering-starter repo measures both: `practices/repo-context/` and `practices/guard-effects/`.
