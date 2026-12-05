import importlib.util
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("updates", ROOT / "scripts/update-dependencies.py")
updates = importlib.util.module_from_spec(spec)
spec.loader.exec_module(updates)


class ContractTests(unittest.TestCase):
    def test_entrypoint_preserves_arguments_and_does_not_eval_startup(self):
        result = subprocess.run(
            ["bash", str(ROOT / "scripts/runtime-entrypoint.sh"), "printf", "%s", "literal $HOME; $(false)"],
            capture_output=True, text=True, check=True,
            env={"STARTUP": "exit 99"},
        )
        self.assertEqual(result.stdout, "literal $HOME; $(false)")

    def test_entrypoint_preserves_exit_status(self):
        result = subprocess.run(["bash", str(ROOT / "scripts/runtime-entrypoint.sh"), "bash", "-c", "exit 42"])
        self.assertEqual(result.returncode, 42)

    def test_update_changes_only_exact_pin(self):
        self.assertEqual(updates.update("ARG PROTON_VERSION=old\nARG OTHER=old\n", "PROTON_VERSION", "new"),
                         "ARG PROTON_VERSION=new\nARG OTHER=old\n")

    def test_update_rejects_missing_or_duplicate_pin(self):
        for text in ["", "ARG X=a\nARG X=b\n"]:
            with self.assertRaises(ValueError):
                updates.update(text, "X", "new")

    def test_no_runtime_game_updates(self):
        for path in (ROOT / "scripts").glob("*entrypoint.sh"):
            self.assertNotIn("steamcmd.sh", path.read_text())


if __name__ == "__main__":
    unittest.main()
