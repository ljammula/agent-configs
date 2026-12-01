import contextlib
import copy
import hashlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "learn"))
import concepts_lib as lib  # noqa: E402
import export  # noqa: E402
import stamp  # noqa: E402

REAL = ROOT / "learn" / "concepts"
SECRET = "zyxwvq"


def opt(text, correct):
    return {"text": text, "correct": correct, "why": f"because {text}"}


def make(cid="demo"):
    checks = [
        {"question": f"q{i}", "options": [opt("a", False), opt("b", True), opt("c", False)]}
        for i in range(3)
    ]
    return {"id": cid, "title": "T", "skill": "s/SKILL.md", "problem": "p",
            "practice": ["x", "y", "z"], "evidence": "e", "checks": checks, "reviewed": None}


class Base(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)
        self.cdir = self.tmp / "concepts"
        self.cdir.mkdir()
        self.out = self.tmp / "out"
        self.out.mkdir()

    def write(self, concept):
        path = self.cdir / f"{concept['id']}.json"
        path.write_text(json.dumps(concept, indent=2) + "\n", encoding="utf-8")
        return path

    def run_export(self, *extra):
        deny = self.tmp / "default-deny.txt"
        if not deny.exists():
            deny.write_text("zz-word-never-in-fixtures\n", encoding="utf-8")
        argv = ["--concepts", str(self.cdir), "--out", str(self.out), "--commit", "abc123", "--deny", str(deny), *extra]
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = export.main(argv)
        return code, out.getvalue(), err.getvalue()


class DenyRequiredTests(Base):
    def call(self, argv):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            return export.main(argv), err.getvalue()

    def test_export_without_deny_fails_and_writes_nothing(self):
        code, err = self.call(["--concepts", str(self.cdir), "--out", str(self.out), "--commit", "abc"])
        self.assertEqual(code, 2)
        self.assertIn("--deny", err)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_deny_file_with_no_words_fails(self):
        empty = self.tmp / "empty.txt"
        empty.write_text("# only a comment\n\n", encoding="utf-8")
        code, err = self.call(["--concepts", str(self.cdir), "--out", str(self.out), "--commit", "abc",
                               "--deny", str(empty)])
        self.assertEqual(code, 1)
        self.assertEqual(list(self.out.iterdir()), [])


class HashTests(unittest.TestCase):
    def test_hash_matches_independent_computation(self):
        c = make()
        body = {k: v for k, v in c.items() if k != "reviewed"}
        text = json.dumps(body, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
        self.assertEqual(lib.review_hash(c), hashlib.sha256(text.encode()).hexdigest())

    def test_hash_ignores_reviewed_key(self):
        a, b = make(), make()
        b["reviewed"] = {"by": "x", "date": "2026-01-01", "sha256": "whatever"}
        self.assertEqual(lib.review_hash(a), lib.review_hash(b))

    def test_hash_changes_with_content(self):
        a, b = make(), make()
        b["problem"] = "other"
        self.assertNotEqual(lib.review_hash(a), lib.review_hash(b))


class GateTests(Base):
    def test_stamp_then_export_exports_it(self):
        path = self.write(make())
        stamp.stamp(path, "owner", "2026-12-01")
        code, _, _ = self.run_export()
        self.assertEqual(code, 0)
        bundle = json.loads((self.out / "bundle.json").read_text())
        self.assertEqual([c["id"] for c in bundle["concepts"]], ["demo"])
        self.assertEqual(bundle["concepts"][0]["reviewed"], {"by": "owner", "date": "2026-12-01"})

    def test_edit_after_stamp_is_stale_and_skipped(self):
        path = self.write(make())
        stamp.stamp(path, "owner", "2026-12-01")
        data = json.loads(path.read_text())
        data["problem"] = "changed after review"
        path.write_text(json.dumps(data))
        code, _, err = self.run_export()
        self.assertEqual(code, 0)
        self.assertIn("demo.json edited after review; re-review", err)
        bundle = json.loads((self.out / "bundle.json").read_text())
        self.assertEqual(bundle["concepts"], [])

    def test_drafts_skipped(self):
        self.write(make("one"))
        self.write(make("two"))
        code, _, err = self.run_export()
        self.assertEqual(code, 0)
        self.assertIn("2 drafts skipped", err)
        manifest = json.loads((self.out / "manifest.json").read_text())
        self.assertEqual(manifest["concepts"], 0)

    def test_concepts_sorted_by_id(self):
        for cid in ("b", "a"):
            stamp.stamp(self.write(make(cid)), "o", "2026-12-01")
        self.run_export()
        bundle = json.loads((self.out / "bundle.json").read_text())
        self.assertEqual([c["id"] for c in bundle["concepts"]], ["a", "b"])

    def test_manifest_sha_equals_bundle_bytes_hash(self):
        stamp.stamp(self.write(make()), "o", "2026-12-01")
        self.run_export()
        manifest = json.loads((self.out / "manifest.json").read_text())
        expected = hashlib.sha256((self.out / "bundle.json").read_bytes()).hexdigest()
        self.assertEqual(manifest["bundle_sha256"], expected)
        self.assertEqual((manifest["commit"], manifest["concepts"]), ("abc123", 1))

    def test_list_reports_statuses(self):
        stamp.stamp(self.write(make("done")), "o", "2026-12-01")
        self.write(make("todo"))
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = export.main(["--concepts", str(self.cdir), "--list"])
        self.assertEqual(code, 0)
        self.assertEqual(out.getvalue().splitlines(), ["done: reviewed", "todo: draft"])

    def test_missing_out_dir_fails(self):
        self.out.rmdir()
        code, _, _ = self.run_export()
        self.assertEqual(code, 1)


class ShapeTests(Base):
    def assert_invalid(self, concept):
        self.write(concept)
        code, _, err = self.run_export()
        self.assertEqual(code, 1)
        self.assertIn("invalid:", err)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_two_correct_options_fails(self):
        c = make()
        c["checks"][0]["options"][0]["correct"] = True
        self.assert_invalid(c)

    def test_missing_why_fails(self):
        c = make()
        c["checks"][1]["options"][2]["why"] = " "
        self.assert_invalid(c)

    def test_two_checks_fails(self):
        c = make()
        c["checks"].pop()
        self.assert_invalid(c)

    def test_id_must_match_file_stem(self):
        c = make("abc")
        path = self.write(c)
        path.rename(self.cdir / "other.json")
        code, _, _ = self.run_export()
        self.assertEqual(code, 1)

    def test_one_invalid_file_blocks_valid_ones(self):
        stamp.stamp(self.write(make("good")), "o", "2026-12-01")
        bad = make("bad")
        bad["checks"].pop()
        self.write(bad)
        code, _, _ = self.run_export()
        self.assertEqual(code, 1)
        self.assertEqual(list(self.out.iterdir()), [])


class LeakTests(Base):
    def deny_file(self, text):
        path = self.tmp / "deny.txt"
        path.write_text(text, encoding="utf-8")
        return path

    def test_leak_fails_writes_nothing_and_hides_word(self):
        c = make()
        c["problem"] = f"mentions {SECRET.upper()} here"
        stamp.stamp(self.write(c), "o", "2026-12-01")
        deny = self.deny_file(f"# comment\n\n{SECRET}\n")
        code, out, err = self.run_export("--deny", str(deny))
        self.assertEqual(code, 1)
        self.assertIn("demo", err)
        self.assertIn("deny.txt line 3", err)
        self.assertNotIn(SECRET, (out + err).lower())
        self.assertEqual(list(self.out.iterdir()), [])

    def test_clean_content_passes_deny_list(self):
        stamp.stamp(self.write(make()), "o", "2026-12-01")
        code, _, _ = self.run_export("--deny", str(self.deny_file("# only a comment\n\nnotpresent\n")))
        self.assertEqual(code, 0)

    def test_draft_content_is_not_leak_checked(self):
        c = make()
        c["problem"] = SECRET
        self.write(c)
        code, _, _ = self.run_export("--deny", str(self.deny_file(SECRET + "\n")))
        self.assertEqual(code, 0)


class RealConceptTests(unittest.TestCase):
    IDS = {"agent-brief", "model-routing", "before-done", "live-validation",
           "pre-pr-review", "karpathy-guidelines"}

    def test_six_real_concepts_validate_and_are_drafts(self):
        concepts = lib.load_concepts(REAL)
        self.assertEqual({c["id"] for c in concepts}, self.IDS)
        for c in concepts:
            self.assertEqual(lib.status(c), "draft", c["id"])
            self.assertTrue((ROOT / c["skill"]).is_file(), c["skill"])

    def test_real_concepts_export_zero(self):
        groups = lib.partition(lib.load_concepts(REAL))
        self.assertEqual((len(groups["reviewed"]), len(groups["draft"])), (0, 6))


if __name__ == "__main__":
    unittest.main()
