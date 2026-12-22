"""Тесты проектных правил Dwarfcraft (.claude/crew/project_rules.py)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import crewlib
import project_rules

ROOT = Path(__file__).resolve().parents[3]
PRETOOL = ROOT / ".claude/crew/hooks/pretool.py"


class MediaGuardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="dc-rules-"))
        (self.tmp / ".claude/crew/state").mkdir(parents=True)
        shutil.copy2(ROOT / ".claude/crew/roles.json", self.tmp / ".claude/crew/roles.json")
        shutil.copy2(ROOT / ".claude/crew/project_rules.py", self.tmp / ".claude/crew/project_rules.py")
        self.cfg = crewlib.load_config(self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _make_file(self, rel: str, size_bytes: int) -> Path:
        p = self.tmp / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"\x89PNG" + b"0" * max(0, size_bytes - 4))
        return p

    def _ctx(self, role: str, path: Path, tool: str = "read_file", cfg: dict | None = None):
        arg_key = "Path" if tool == "read_file" else "file_path"
        return crewlib.RuleContext(tool, {arg_key: str(path)}, role, cfg or self.cfg, self.tmp, self.tmp)

    def test_art_allows_compact_preview_and_blocks_heavy_png(self):
        small = self._make_file("sandbox/art/preview.jpg", 95 * 1024)
        heavy = self._make_file("sandbox/art/raw_gen.png", 900 * 1024)

        self.assertIsNone(project_rules.check(self._ctx("art", small)))
        reason = project_rules.check(self._ctx("art", heavy))
        self.assertIsNotNone(reason)
        self.assertIn("24 MiB", reason)
        self.assertIn("250", reason)

    def test_other_roles_have_higher_screenshot_limit(self):
        shot = self._make_file("sandbox/ui/shot.png", 500 * 1024)
        huge = self._make_file("sandbox/ui/raw_4k.png", 1500 * 1024)

        self.assertIsNone(project_rules.check(self._ctx("ui", shot)))
        reason = project_rules.check(self._ctx("ui", huge))
        self.assertIsNotNone(reason)
        self.assertIn("1024", reason)

    def test_non_images_and_missing_files_ignored(self):
        big_txt = self._make_file("docs/big.md", 2 * 1024 * 1024)
        self.assertIsNone(project_rules.check(self._ctx("art", big_txt)))
        self.assertIsNone(project_rules.check(self._ctx("art", self.tmp / "missing.png")))

    def test_cumulative_session_budget_blocks_and_resets_on_new_session(self):
        cfg = json.loads(json.dumps(self.cfg))
        cfg["custom"]["media_guard"]["max_session_mb"] = 0.25  # 256 KB
        (self.tmp / ".claude/crew/state/art.agy.session").write_text("conv-1\n", encoding="utf-8")

        p1 = self._make_file("sandbox/art/p1.jpg", 120 * 1024)
        p2 = self._make_file("sandbox/art/p2.jpg", 120 * 1024)
        p3 = self._make_file("sandbox/art/p3.jpg", 120 * 1024)

        self.assertIsNone(project_rules.check(self._ctx("art", p1, cfg=cfg)))
        self.assertIsNone(project_rules.check(self._ctx("art", p2, cfg=cfg)))
        blocked = project_rules.check(self._ctx("art", p3, cfg=cfg))
        self.assertIsNotNone(blocked)
        self.assertIn("crew restart art --new", blocked)

        # Новая сессия (после crew restart art --new) сбрасывает счётчик автоматически
        (self.tmp / ".claude/crew/state/art.agy.session").write_text("conv-2\n", encoding="utf-8")
        self.assertIsNone(project_rules.check(self._ctx("art", p3, cfg=cfg)))

    def test_pretool_hook_enforces_media_guard_for_agy(self):
        heavy = self._make_file("sandbox/art/raw_2mb.png", 2 * 1024 * 1024)
        small = self._make_file("sandbox/art/preview_80kb.jpg", 80 * 1024)
        env = dict(os.environ, CREW_ROOT=str(self.tmp), CREW_ROLE="art", CREW_ROLE_CLI="agy")

        for path, expected in ((heavy, "deny"), (small, "allow")):
            payload = {
                "hookEventName": "PreToolUse",
                "cwd": str(self.tmp),
                "toolCall": {"id": "1", "name": "read_file", "args": {"Path": str(path)}},
            }
            r = subprocess.run([sys.executable, str(PRETOOL)], input=json.dumps(payload),
                               env=env, capture_output=True, text=True, timeout=15)
            self.assertEqual(r.returncode, 0, r.stderr)
            out = json.loads(r.stdout)
            self.assertEqual(out["decision"], expected, out)


if __name__ == "__main__":
    unittest.main()
