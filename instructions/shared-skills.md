## Shared skills

- Before delegating to a subagent or task: `agent-brief`.
- Vetted third-party skills: `hallmark`, `grill-with-docs`, `grilling`, `domain-modeling`
  (`claude/skills/<name>/UPSTREAM.md`).
- `hallmark` in a subagent or non-interactive run only when the task names it (it asks questions and may start
  the app). `/grill-with-docs` may run subagents and write `GLOSSARY.md` and `docs/adr/`. "Grill me": `grilling`
  only, no files. Otherwise `domain-modeling` only when I ask for a glossary or ADR.
- A session handoff: `handoff`.
