# Local ai-stack model endpoints

**The "Resident routes" table is current as of 2026-11-21.** The runtime
repository is `~/code/ai-stack`; its launchers and package locks are the source
of truth. This file records only what agent configurations need to choose or call
a route. Older records: [research/local-ai-stack-history.md](research/local-ai-stack-history.md).

## Reaching this host

`AI_STACK_HOST` (`~/.zshenv`) is the Tailscale MagicDNS short name,
`<studio-host>`. Use the full `<studio-host>.<tailnet>.ts.net` where Tailscale's
resolver isn't the active nameserver, and `<studio-host>.lan` only if Tailscale
is down, never a raw IP. Tailscale routes all ports between tailnet devices, so
plain `http://<name>:8080/...` works.

## Resident routes

| Route | Model and role | Runtime | Measured sustained decode |
|---|---|---|---:|
| `:8080/v1` | `qwen38-flash-next` (Qwen3.8 Flash-Next IQ3_XXS; the old ids `qwen38-mtplx-quality` and the MTPLX model path are still accepted), coding, blind same-model review, and triage | Strata (Metal), `ai-stack/scripts/serve_strata.sh` (launchd `com.aistack.strata`), backend 127.0.0.1:18084, since 2026-10-15 | ~71-75 tok/s decode (Strata log, 2026-11-21) |
| `:8081/v1` | none: the proxy route to 127.0.0.1:18081 answers 502 `upstream_unavailable` (checked 2026-11-21) | — | — |
| `:8082/v1` | `gemma-4-26b-a4b-it`, dedicated reviewer for `cross-model-review.ts` (`AI_REVIEW_BASE_URL`/`AI_REVIEW_MODEL` in `~/.zshenv`) | TurboFieldfare (launchd `com.aistack.turbofieldfare`), backend 127.0.0.1:18083 | not measured on this route |

## Client rules

- Shell clients discover the model id from `GET /v1/models` immediately before a
  request and send that exact id in `model`; the proxy returns HTTP 400
  `model_mismatch` for an omitted or stale id. Pi declares models statically:
  update `pi/extensions/ai-stack-local.ts`, the reviewer settings and the Pi
  settings when a route changes.
- `GET /proxy/health` shows activity, rejected requests, queue timeouts and
  upstream failures.
- Preserve stable prompt prefixes where practical.
- Treat local-model output as evidence to check, not a result.

`local-review.sh` and `triage.sh` discover the model id themselves. Aider-based
local dispatch stays removed after its cost and latency benchmark.

## Review topology

| Caller | Reviewer | Independence |
|---|---|---|
| Pi's `cross-model-review.ts` | `AI_REVIEW_BASE_URL` / `AI_REVIEW_MODEL` (`~/.zshenv`): the Gemma reviewer on `:8082` | Independent model; pointed back at `:8080` it must be labeled `blind-self-review` |
| Local-review script called by Claude or Codex | Qwen on `:8080` | Cross-model (their primary model is a cloud one) |
| Local-review script called by Pi | Qwen on `:8080` | Same model family: a second pass, say so |

Structured output and speculative decoding are mutually exclusive on this
stack, so never run the Gemma reviewer with `GEMMA_MTP=1`: every reviewer request
would be rejected.
