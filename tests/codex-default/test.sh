#!/usr/bin/env bash
# Checks codex/set-default-model.sh on throwaway files.
set -euo pipefail
repo="$(cd "$(dirname "$0")/../.." && pwd)"
set_model="$repo/codex/set-default-model.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# No file yet.
"$set_model" "$tmp/new/config.toml" m1 >/dev/null
[[ $(cat "$tmp/new/config.toml") == 'model = "m1"' ]] || fail "new file"

# An existing top-level key is replaced; a table's own model key is left alone.
printf '# mine\nmodel = "old"\nmodel_reasoning_effort = "high"\n\n[profiles.x]\nmodel = "keep"\n' > "$tmp/a.toml"
cp "$tmp/a.toml" "$tmp/a.orig"
"$set_model" "$tmp/a.toml" m1 >/dev/null
diff <(printf '# mine\nmodel = "m1"\nmodel_reasoning_effort = "high"\n\n[profiles.x]\nmodel = "keep"\n') "$tmp/a.toml" || fail "replace"
cmp -s "$tmp/a.orig" "$tmp/a.toml.before-default-model" || fail "backup"

# Only a table has a model key: add the top-level one above it.
printf '[mcp_servers."a b"]\nmodel = "keep"\n' > "$tmp/b.toml"
"$set_model" "$tmp/b.toml" m1 >/dev/null
diff <(printf 'model = "m1"\n[mcp_servers."a b"]\nmodel = "keep"\n') "$tmp/b.toml" || fail "insert"

# Running again changes nothing.
cp "$tmp/b.toml" "$tmp/b.once"
"$set_model" "$tmp/b.toml" m1 >/dev/null
cmp -s "$tmp/b.once" "$tmp/b.toml" || fail "not idempotent"
echo "codex default model: ok"
