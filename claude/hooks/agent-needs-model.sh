#!/bin/bash
# PreToolUse on Agent: refuse a call that names no model, so the tier is chosen per call (model-routing).
# Allowed without one: Explore (its own Haiku frontmatter) and fork (always runs on the parent's model).
input=$(cat)
model=$(printf '%s' "$input" | /usr/bin/python3 -c 'import json,sys; d=json.load(sys.stdin).get("tool_input") or {}; print(d.get("model") or "")')
kind=$(printf '%s' "$input" | /usr/bin/python3 -c 'import json,sys; d=json.load(sys.stdin).get("tool_input") or {}; print(d.get("subagent_type") or "")')
case "$kind" in Explore|fork) exit 0 ;; esac
if [ -z "$model" ]; then
  echo "Agent call refused: name a model (haiku, sonnet, opus or fable) per the model-routing skill." >&2
  exit 2
fi
exit 0
