#!/usr/bin/env python3
"""Writes each agent's instruction file from the parts beside this script.

`build.py` writes them; `build.py --check` writes nothing and fails when a file differs.
"""
import sys
from pathlib import Path

PARTS = Path(__file__).resolve().parent
TARGETS = {
    "claude/CLAUDE.md": ("Global Claude preferences", ("core", "shared-skills", "local-models", "claude")),
    "codex/AGENTS.md": ("Global instructions", ("core", "local-models")),
    "copilot/copilot-instructions.md": ("Global Copilot instructions", ("core", "shared-skills")),
    "pi/AGENTS.md": ("Global instructions", ("core", "pi")),
}


def render(title: str, parts: tuple) -> str:
    notice = "<!-- Generated from instructions/ by `make instructions`. Edit the parts, not this file. -->"
    body = [(PARTS / f"{part}.md").read_text().strip() for part in parts]
    return "\n\n".join([notice, f"# {title}", *body]) + "\n"


def main(argv: list) -> int:
    check = argv == ["--check"]
    if argv and not check:
        print("usage: build.py [--check]", file=sys.stderr)
        return 2
    stale = []
    for name, (title, parts) in TARGETS.items():
        target, text = PARTS.parent / name, render(title, parts)
        if target.is_file() and target.read_text() == text:
            continue
        stale.append(name)
        if not check:
            target.write_text(text)
    for name in stale:
        print(f"{'out of date' if check else 'wrote'}: {name}", file=sys.stderr if check else sys.stdout)
    if check and stale:
        print("Edit instructions/, not the generated file, then run `make instructions`.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
