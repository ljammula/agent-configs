#!/usr/bin/env python3
"""Writes each agent's instruction file from the parts beside this script, and the work
profile's Claude settings (the hooks of claude/settings.json, nothing personal).

`build.py` writes them; `build.py --check` writes nothing and fails when a file differs.
"""
import json
import sys
from pathlib import Path

PARTS = Path(__file__).resolve().parent
TARGETS = {
    "claude/CLAUDE.md": ("Global Claude preferences", ("core", "personal", "shared-skills", "local-models", "claude")),
    "codex/AGENTS.md": ("Global instructions", ("core", "personal", "local-models")),
    "copilot/copilot-instructions.md": ("Global Copilot instructions", ("core", "personal", "shared-skills")),
    "pi/AGENTS.md": ("Global instructions", ("core", "personal", "pi", "pi-local")),
}
# Accounts, the workplace rule and the home stack. `install.sh --profile work` installs the files without them.
PERSONAL = ("personal", "local-models", "pi-local")
for _name, (_title, _parts) in list(TARGETS.items()):
    TARGETS["work/%s.md" % _name.split("/")[0]] = (_title, tuple(p for p in _parts if p not in PERSONAL))


def render(title: str, parts: tuple) -> str:
    notice = "<!-- Generated from instructions/ by `make instructions`. Edit the parts, not this file. -->"
    body = [(PARTS / f"{part}.md").read_text().strip() for part in parts]
    return "\n\n".join([notice, f"# {title}", *body]) + "\n"


def outputs() -> dict:
    files = {name: render(title, parts) for name, (title, parts) in TARGETS.items()}
    hooks = json.loads((PARTS.parent / "claude/settings.json").read_text())["hooks"]
    files["work/claude-settings.json"] = json.dumps({"hooks": hooks}, indent=2) + "\n"
    return files


def main(argv: list) -> int:
    check = argv == ["--check"]
    if argv and not check:
        print("usage: build.py [--check]", file=sys.stderr)
        return 2
    stale = []
    for name, text in outputs().items():
        target = PARTS.parent / name
        if target.is_file() and target.read_text() == text:
            continue
        stale.append(name)
        if not check:
            target.parent.mkdir(exist_ok=True)
            target.write_text(text)
    for name in stale:
        print(f"{'out of date' if check else 'wrote'}: {name}", file=sys.stderr if check else sys.stdout)
    if check and stale:
        print("Edit instructions/, not the generated file, then run `make instructions`.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
