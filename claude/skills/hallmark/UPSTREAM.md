# Upstream

| Field   | Value |
| ------- | ----- |
| Source  | https://github.com/nutlope/hallmark/tree/main/skills/hallmark |
| Commit  | `04977e15f3dfd6ee4b74c887dac3eb52665d6c92` (hallmark 2.0.0, 2026-11-11) |
| License | MIT (`LICENSE`, the skill's own copy) |
| Payload | What upstream's `scripts/install.mjs` installs: `SKILL.md`, `LICENSE`, `references/`, `scripts/` without `scripts/fixtures/`, `agents/` |
| Audit   | 2026-12-04, two independent passes: `SKILL.md` read in full; `references/flow.md` and `brand-truth.md` read in full, the rest grepped; every script scanned for network, process, environment and file access, and `install.mjs`, `install-hook.mjs`, `lint-hook.mjs`, `imagegen.mjs` read in full. No prompt injection, credential access, obfuscation or data exfiltration. |

What the scripts reach outside the project they run on:

| Script | Reaches |
| ------ | ------- |
| `imagegen.mjs` | `https://api.together.xyz/v1/images/generations` with the image prompt, only when `TOGETHER_API_KEY` is set (opt-in) |
| `theme.mjs photos --save` | Wikimedia Commons image downloads (`https://upload.wikimedia.org/` only) |
| `sloplint.mjs --render`, `capture.mjs`, `picture.mjs` | a local Chrome through Puppeteer, resolved from the project's `node_modules` first, then `npm root -g`; `capture.mjs` screenshots any URL or file it is given (`--cdp <port>` attaches to a local DevTools endpoint) |
| `install.mjs`, `install-hook.mjs` | write `~/.claude/skills/hallmark` and a `PostToolUse` hook in `settings.json`; not used here: `install.sh` links this copy, and the edit-time hook stays off |

In a project the skill writes `.hallmark/` (log, salt, preflight cache, screenshots), `images/screens/` and
`tokens.css`/`base.css`. Inside the skill folder, which is this checkout, `theme.mjs index` rewrites
`references/themes/index.json` and `picture.mjs` rewrites a theme's `.md`; discard those changes.

What the instructions ask the agent to do beyond writing the page:

- Start the user's app to screenshot it, installing only what its lockfile asks for (`references/flow.md`,
  `references/imagery.md`): that runs the project's own scripts.
- Fetch a named brand's homepage and its same-origin CSS (`references/brand-truth.md`; https only, private and loopback
  addresses refused).
- Ask four questions (material, audience, use, tone) before a build. The description triggers on "build or design
  something new" or the name Hallmark, so a request to build something other than a page can match.

Files other than `UPSTREAM.md` are unmodified upstream copies. To update: re-audit the new commit, copy the same
payload, and update this table.
