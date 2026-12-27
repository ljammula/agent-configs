## Local execution harness

Do not delegate code edits to a local model via Aider (benchmarked in
`~/code/local-model-bench`: more cloud tokens, 5-10x slower). Write the edit
yourself.

Read-only local services are still worth using. The served endpoints are:

| Port | Slot | Use |
|---|---|---|
| 8080 | `qwen38-flash-next` (pi's own model) | code, review, log triage |
| 8888 | SearXNG | web search |

They need not run on this machine. `AI_STACK_HOST` names the serving host —
default is `<studio-host>` (already the live default in `~/.zshenv`),
this box's Tailscale MagicDNS short name, resolving via Tailscale's own DNS
rather than the LAN, on or off the LAN as long as Tailscale is running on
both ends. Use the full FQDN `<studio-host>.<tailnet>.ts.net` on a
client where Tailscale's resolver isn't the active DNS nameserver -- the
short form depends on that. Fall back to the LAN mDNS name
`<studio-host>.lan` only if Tailscale is down (never the raw DHCP IP --
that's changed on every reboot). Unset, it defaults to `127.0.0.1`. Every
script and reachability check resolves through it. Check reachability
before relying on any of them — these instructions load on machines without
the stack.

A local model self-corrects mechanical mistakes but not logic bugs. Treat its
output as evidence to verify, never as a trusted result.

`cross-model-review.ts` calls the reviewer named by `AI_REVIEW_BASE_URL` /
`AI_REVIEW_MODEL` (a separate Gemma model on `:8082`, see
`~/code/agent-configs/local-ai-stack.md`). The local-review scripts call the
same Qwen model as the primary agent: a blind second pass, not model diversity.

Pi has no built-in sandbox. `protected-paths.ts` guards only Pi's `write` and
`edit` tools, while `bash` still runs with this user's host permissions. Do not
treat extension guardrails as filesystem, credential, network, or deployment
isolation; unattended or untrusted work belongs in an OS/container boundary.
