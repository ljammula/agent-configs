"""Pure logic for learning-hub concepts: load, validate, hash, partition, leak check."""
import hashlib
import json
from pathlib import Path
from urllib.parse import urlsplit

KEYS = {"id", "title", "skill", "problem", "practice", "evidence", "checks", "reviewed"}
OPTIONAL_KEYS = {"exercise"}
EXERCISE_KEYS = {"repo", "tag", "check"}
CHECKS_PER_CONCEPT = 3


class InvalidConcept(Exception):
    pass


def review_hash(concept: dict) -> str:
    body = {k: v for k, v in concept.items() if k != "reviewed"}
    text = json.dumps(body, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _validate_option(where: str, opt: object) -> None:
    if not isinstance(opt, dict) or set(opt) != {"text", "correct", "why"}:
        raise InvalidConcept(f"{where}: option needs exactly text, correct, why")
    if not isinstance(opt["correct"], bool):
        raise InvalidConcept(f"{where}: correct must be a boolean")
    for key in ("text", "why"):
        if not isinstance(opt[key], str) or not opt[key].strip():
            raise InvalidConcept(f"{where}: option {key} is empty")


def _validate_check(where: str, check: object) -> None:
    if not isinstance(check, dict) or set(check) != {"question", "options"}:
        raise InvalidConcept(f"{where}: check needs exactly question, options")
    if not isinstance(check["question"], str) or not check["question"].strip():
        raise InvalidConcept(f"{where}: question is empty")
    options = check["options"]
    if not isinstance(options, list) or not 3 <= len(options) <= 4:
        raise InvalidConcept(f"{where}: needs 3-4 options")
    for opt in options:
        _validate_option(where, opt)
    if sum(1 for o in options if o["correct"]) != 1:
        raise InvalidConcept(f"{where}: needs exactly one correct option")


def _validate_reviewed(name: str, reviewed: object) -> None:
    if reviewed is None:
        return
    if not isinstance(reviewed, dict) or set(reviewed) != {"by", "date", "sha256"}:
        raise InvalidConcept(f"{name}: reviewed needs by, date, sha256")


def _validate_exercise(stem: str, exercise: object) -> None:
    if not isinstance(exercise, dict) or set(exercise) != EXERCISE_KEYS:
        raise InvalidConcept(f"{stem}: exercise needs exactly {sorted(EXERCISE_KEYS)}")
    for key in sorted(EXERCISE_KEYS):
        if not isinstance(exercise[key], str) or not exercise[key].strip():
            raise InvalidConcept(f"{stem}: exercise {key} is empty")
    url = urlsplit(exercise["repo"])
    if url.scheme != "https" or not url.netloc:
        raise InvalidConcept(f"{stem}: exercise repo must be an https URL with a host")


def validate(concept: object, stem: str) -> None:
    if not isinstance(concept, dict) or not KEYS <= set(concept) <= KEYS | OPTIONAL_KEYS:
        raise InvalidConcept(
            f"{stem}: keys must be {sorted(KEYS)} plus optionally {sorted(OPTIONAL_KEYS)}"
        )
    if concept["id"] != stem:
        raise InvalidConcept(f"{stem}: id {concept['id']!r} does not match file name")
    for key in ("title", "skill", "problem", "evidence"):
        if not isinstance(concept[key], str) or not concept[key].strip():
            raise InvalidConcept(f"{stem}: {key} is empty")
    practice = concept["practice"]
    if not isinstance(practice, list) or not 3 <= len(practice) <= 6:
        raise InvalidConcept(f"{stem}: practice needs 3-6 bullets")
    if not all(isinstance(step, str) and step.strip() for step in practice):
        raise InvalidConcept(f"{stem}: every practice bullet must be non-empty text")
    if "exercise" in concept:
        _validate_exercise(stem, concept["exercise"])
    checks = concept["checks"]
    allowed = (0, CHECKS_PER_CONCEPT) if "exercise" in concept else (CHECKS_PER_CONCEPT,)
    if not isinstance(checks, list) or len(checks) not in allowed:
        raise InvalidConcept(
            f"{stem}: needs exactly {CHECKS_PER_CONCEPT} checks (or none when it has an exercise)"
        )
    for i, check in enumerate(checks, 1):
        _validate_check(f"{stem} check {i}", check)
    _validate_reviewed(stem, concept["reviewed"])


def load_concepts(directory: Path) -> list[dict]:
    concepts = []
    for path in sorted(directory.glob("*.json")):
        try:
            concept = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as err:
            raise InvalidConcept(f"{path.stem}: not valid JSON ({err})") from err
        validate(concept, path.stem)
        concepts.append(concept)
    return concepts


def status(concept: dict) -> str:
    reviewed = concept["reviewed"]
    if reviewed is None:
        return "draft"
    return "reviewed" if reviewed["sha256"] == review_hash(concept) else "stale"


def partition(concepts: list[dict]) -> dict[str, list[dict]]:
    groups: dict[str, list[dict]] = {"reviewed": [], "draft": [], "stale": []}
    for concept in concepts:
        groups[status(concept)].append(concept)
    return groups


def missing_skills(concepts: list[dict], root: Path) -> list[str]:
    """Ids whose skill is not a file inside root (the agent-configs checkout)."""
    base = root.resolve()
    missing = []
    for concept in concepts:
        path = (base / concept["skill"]).resolve()
        if not path.is_relative_to(base) or not path.is_file():
            missing.append(concept["id"])
    return missing


def public_form(concept: dict) -> dict:
    out = dict(concept)
    out["reviewed"] = {"by": concept["reviewed"]["by"], "date": concept["reviewed"]["date"]}
    return out


def parse_deny(text: str) -> list[tuple[int, str]]:
    words = []
    for number, line in enumerate(text.splitlines(), 1):
        word = line.strip()
        if word and not word.startswith("#"):
            words.append((number, word.lower()))
    return words


def leak_hits(concepts: list[dict], deny: dict[str, list[tuple[int, str]]]) -> list[tuple[str, str, int]]:
    """Return (concept id, deny file, line number) per hit; never the word."""
    hits = []
    for concept in concepts:
        text = json.dumps(concept, ensure_ascii=False).lower()
        for name, words in deny.items():
            for number, word in words:
                if word in text:
                    hits.append((concept["id"], name, number))
    return hits


def bundle_bytes(exported: list[dict]) -> bytes:
    bundle = {
        "schema": 1,
        "source": "agent-configs",
        "concepts": [public_form(c) for c in sorted(exported, key=lambda c: c["id"])],
    }
    return (json.dumps(bundle, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def manifest_bytes(bundle: bytes, commit: str, count: int) -> bytes:
    manifest = {
        "schema": 1,
        "source": "agent-configs",
        "commit": commit,
        "bundle_sha256": hashlib.sha256(bundle).hexdigest(),
        "concepts": count,
    }
    return (json.dumps(manifest, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
