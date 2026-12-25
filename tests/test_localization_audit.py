"""Unit tests for EN/RU localization parity audit."""

from __future__ import annotations

import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIT_SCRIPT = ROOT / "tools" / "audit_localization.py"


class TestLocalizationAudit(unittest.TestCase):
    """Runs tools/audit_localization.py and verifies zero parity regressions."""

    def test_audit_script_exists(self) -> None:
        self.assertTrue(AUDIT_SCRIPT.is_file(), f"Missing {AUDIT_SCRIPT}")

    def test_full_localization_parity(self) -> None:
        proc = subprocess.run(
            [sys.executable, str(AUDIT_SCRIPT)],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(
            proc.returncode,
            0,
            msg=f"Localization audit failed:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}",
        )
        self.assertIn("LOCALIZATION AUDIT PASSED", proc.stdout)


if __name__ == "__main__":
    unittest.main()
