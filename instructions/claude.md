## Agents, models and sessions

- Work in the main session by default; small changes stay there. Use a subagent when I ask, for delegated work,
  for independent parallel work, for the required review or the Fable opinion.
- On a real decision (merge or not, which build, a design fork), get one second opinion from a subagent with
  `model: "fable"`, with capped output, and say where it disagrees. Skip it for small choices and in conserve
  mode.
- Use the cheapest model that can do the job: Haiku for searches and mechanical work, Sonnet for implementation
  and routine review, Opus for design, trust-boundary review and merges.
- Load `model-routing` before delegating implementation or review.
  `model-routing` picks the tool by weekly usage: above 80% Codex implements; from 84% (conserve mode) there is no
  fallback, so if Codex is unavailable, stop and tell me. Conserve mode also turns off `/grill-with-docs`
  subagents.
- Trust-boundary or correctness-critical review (credentials, sandbox, gates, merges) goes to a fresh Opus
  subagent that did not write the change (conserve mode: as `model-routing` says). Opus triages those findings and
  gives the verdict.
- A Codex adversarial review (when a project rule or I ask): `codex-review`.
- `reverse-engineer-anything` is vetted third-party too (`claude/skills/reverse-engineer-anything/UPSTREAM.md`).
- For a small mechanical follow-up to a headless run, start a fresh session with a self-contained prompt instead
  of resuming the long one.
