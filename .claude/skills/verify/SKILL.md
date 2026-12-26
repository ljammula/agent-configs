---
name: verify
description: Verify a change to this repo before committing it or calling it done.
---

# Verify a change

Run `make verify` from the repo root. If the diff touches `pi/`, also run `make verify-pi`
(it needs `npm install` in `pi/` and the
`pi-harness-hardening` clone beside this repo). If it touches `claude/mods/`, also run
`claude plugin test claude/mods/<name>`. Report each command and its result, and name anything
not run and why.
