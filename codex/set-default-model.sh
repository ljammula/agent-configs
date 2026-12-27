#!/usr/bin/env bash
# set-default-model.sh <config.toml> <model>
# Sets the top-level `model` key and keeps everything else. When an existing file
# changes, the previous one is saved beside it as <config.toml>.before-default-model.
set -euo pipefail

config="${1:?usage: set-default-model.sh <config.toml> <model>}"
model="${2:?usage: set-default-model.sh <config.toml> <model>}"
mkdir -p "$(dirname "$config")"

if [[ ! -e "$config" ]]; then
  printf 'model = "%s"\n' "$model" > "$config"
  echo "set: model = $model in $config"
  exit 0
fi

tmp="$(mktemp)"
trap 'rm -f "${tmp:?}"' EXIT
# A top-level key is one above the first [table] header. Without one, add it first.
awk -v line="model = \"$model\"" '
  /^[ \t]*\[\[?[A-Za-z0-9_."'\'' -]+\]\]?[ \t]*(#.*)?$/ { in_table = 1 }
  !in_table && !found && /^[ \t]*model[ \t]*=/ { found = NR; rows[NR] = line; next }
  { rows[NR] = $0 }
  END {
    if (!found) print line
    for (i = 1; i <= NR; i++) print rows[i]
  }
' "$config" > "$tmp"

if cmp -s "$tmp" "$config"; then
  echo "ok (already set): model = $model in $config"
  exit 0
fi
cp -p "$config" "$config.before-default-model"
cat "$tmp" > "$config"   # keeps the file's mode, and a symlink if it is one
echo "set: model = $model in $config (previous saved as $config.before-default-model)"
