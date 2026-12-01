#!/usr/bin/env python3
"""Export owner-reviewed learning concepts as a bundle for the learning hub."""
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import concepts_lib as lib  # noqa: E402

DEFAULT_CONCEPTS = Path(__file__).resolve().parent / "concepts"


def parse_args(argv: list[str]) -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--concepts", type=Path, default=DEFAULT_CONCEPTS)
    p.add_argument("--list", action="store_true", help="print each concept id and status")
    p.add_argument("--out", type=Path)
    p.add_argument("--deny", type=Path, action="append", default=[])
    p.add_argument("--commit")
    return p.parse_args(argv)


def report_skipped(groups: dict[str, list[dict]]) -> None:
    for concept in groups["stale"]:
        print(f"warning: {concept['id']}.json edited after review; re-review", file=sys.stderr)
    drafts = ", ".join(c["id"] for c in groups["draft"])
    print(f"{len(groups['draft'])} drafts skipped: {drafts}", file=sys.stderr)


def load_deny(paths: list[Path]) -> dict[str, list[tuple[int, str]]]:
    return {p.name: lib.parse_deny(p.read_text(encoding="utf-8")) for p in paths}


def run_list(directory: Path) -> int:
    for concept in lib.load_concepts(directory):
        print(f"{concept['id']}: {lib.status(concept)}")
    return 0


def run_export(args: argparse.Namespace) -> int:
    if args.out is None or args.commit is None:
        print("error: --out and --commit are required", file=sys.stderr)
        return 2
    if not args.deny:
        print("error: --deny <file> is required; the leak check never runs without it", file=sys.stderr)
        return 2
    if not args.out.is_dir():
        print(f"error: --out {args.out} must already exist", file=sys.stderr)
        return 1
    deny = load_deny(args.deny)
    if not any(deny.values()):
        print("error: the deny lists hold no words", file=sys.stderr)
        return 1
    groups = lib.partition(lib.load_concepts(args.concepts))
    report_skipped(groups)
    exported = groups["reviewed"]
    for cid, name, line in lib.leak_hits([lib.public_form(c) for c in exported], deny):
        print(f"leak: concept {cid} matched {name} line {line}", file=sys.stderr)
        return 1
    bundle = lib.bundle_bytes(exported)
    (args.out / "bundle.json").write_bytes(bundle)
    (args.out / "manifest.json").write_bytes(lib.manifest_bytes(bundle, args.commit, len(exported)))
    print(f"exported {len(exported)} concepts to {args.out}")
    return 0


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    try:
        return run_list(args.concepts) if args.list else run_export(args)
    except lib.InvalidConcept as err:
        print(f"invalid: {err}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
