"""Unit tests for TA-12 ② combat animation SSOT & CI data lint."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import lint_combat_anims  # noqa: E402


class TestCombatAnimLint(unittest.TestCase):
    def test_ssot_and_timing_windows_pass(self) -> None:
        errors, summary = lint_combat_anims.run_lint(skip_godot=False)
        self.assertEqual(
            errors,
            [],
            f"Combat animation lint reported {len(errors)} error(s): {errors}",
        )
        self.assertTrue(summary["passed"])
        self.assertEqual(summary["missing_pairs"], 0)
        self.assertEqual(summary["dead_clips"], [])
        self.assertEqual(summary["missing_res_clips"], [])
        self.assertEqual(summary["foot_lock_failures"], [])
        self.assertEqual(summary["anatomy_failures"], [])
        self.assertEqual(summary["runtime_failures"], [])
        self.assertGreaterEqual(summary["runtime_states_checked"], 20)
        self.assertGreaterEqual(summary["skills_checked"], 46)


if __name__ == "__main__":
    unittest.main()
