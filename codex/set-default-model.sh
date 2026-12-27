#!/usr/bin/env bash
# set-default-model.sh <config.toml> <model>
# Sets the top-level `model` key and keeps everything else. When an existing file
# changes, the previous one is saved beside it as <config.toml>.before-default-model.<time>.
# This is a managed default: a later install sets it again over a `/model` pick.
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
# A top-level key is one above the first [table] line. Without one, add it first.
# Anything this cannot read safely there (multi-line strings, a quoted "model"
# key, a byte-order mark, brackets that do not pair up) is left for the owner to edit.
# LC_ALL=C: compare bytes, so the mark is found by any awk.
if ! LC_ALL=C awk -v line="model = \"$model\"" '
  NR == 1 && substr($0, 1, 3) == "\357\273\277" { unsafe = 1 }
  # depth > 0 means this line is inside a multi-line array, not a key or a header.
  depth == 0 && /^[ \t]*\[/ { in_table = 1 }
  !in_table && !/^[ \t]*#/ {
    if (index($0, "\"\"\"") || index($0, "\047\047\047")) unsafe = 1
    if (depth == 0 && $0 ~ /^[ \t]*["\047]model["\047][ \t]*=/) unsafe = 1
    was = depth
    # Count brackets outside strings and comments.
    copy = $0
    gsub(/"([^"\\]|\\.)*"|\047[^\047]*\047/, "", copy)
    sub(/#.*/, "", copy)
    depth += gsub(/\[/, "", copy) - gsub(/\]/, "", copy)
    if (depth < 0) unsafe = 1
    if (!found && was == 0 && $0 ~ /^[ \t]*model[ \t]*=/) { found = 1; rows[NR] = line; next }
  }
  { rows[NR] = $0 }
  END {
    if (unsafe || depth != 0) exit 3
    if (!found) print line
    for (i = 1; i <= NR; i++) print rows[i]
  }
' "$config" > "$tmp"; then
  echo "skip: cannot edit $config safely; set model = \"$model\" in it yourself" >&2
  exit 0
fi

if cmp -s "$tmp" "$config"; then
  echo "ok (already set): model = $model in $config"
  exit 0
fi
backup="$config.before-default-model.$(date +%Y%m%d%H%M%S)"
cp -p "$config" "$backup"
cat "$tmp" > "$config"   # keeps the file's mode, and a symlink if it is one
echo "set: model = $model in $config (previous saved as $backup)"
