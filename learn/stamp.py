#!/usr/bin/env python3
"""Owner tool: record a review of a concept file (writes reviewed with today's date)."""
import argparse
import datetime
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import concepts_lib as lib  # noqa: E402


def stamp(path: Path, by: str, today: str) -> str:
    concept = json.loads(path.read_text(encoding="utf-8"))
    lib.validate(concept, path.stem)
    digest = lib.review_hash(concept)
    concept["reviewed"] = {"by": by, "date": today, "sha256": digest}
    path.write_text(json.dumps(concept, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return digest


def main(argv: list[str]) -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("file", type=Path)
    p.add_argument("--by", required=True, help="reviewer's GitHub login")
    args = p.parse_args(argv)
    try:
        print(stamp(args.file, args.by, datetime.date.today().isoformat()))
    except lib.InvalidConcept as err:
        print(f"invalid: {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
