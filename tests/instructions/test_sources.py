"""Shared skills have one source, and install.sh only names skills that exist there."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LISTS = ("SHARED_SKILLS", "CLAUDE_ONLY_SKILLS")


class OneSkillSource(unittest.TestCase):
    def test_claude_codex_and_copilot_keep_no_skills_of_their_own(self):
        for agent in ("codex", "copilot"):
            self.assertEqual(list((ROOT / agent).rglob("SKILL.md")), [], agent)

    def test_every_linked_shared_skill_exists(self):
        install = (ROOT / "install.sh").read_text()
        for name in LISTS:
            listed = re.search(rf"^{name}=\(([^)]*)\)", install, re.M)
            self.assertIsNotNone(listed, name)
            for skill in listed.group(1).split():
                self.assertTrue((ROOT / "claude/skills" / skill / "SKILL.md").is_file(), skill)


class WorkProfile(unittest.TestCase):
    def test_work_files_hold_nothing_personal(self):
        personal = re.compile(r"ljammula|narsimha|workplace|AI_STACK|mac-studio|tailscale|qwen|SearXNG|telegram", re.I)
        files = sorted((ROOT / "work").iterdir())
        self.assertEqual([f.name for f in files],
                         ["claude-settings.json", "claude.md", "codex.md", "copilot.md", "pi.md"])
        for path in files:
            self.assertIsNone(personal.search(path.read_text()), path.name)


if __name__ == "__main__":
    unittest.main()
