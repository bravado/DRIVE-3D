import tempfile
from pathlib import Path
import sys
import unittest
from run_checked import run, validate
from run_tests import discover


class ToolingTests(unittest.TestCase):
    def test_discovery_sorted_recursive(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "module").mkdir()
            for path in ["test_z.gd", "helper.gd", "module/test_a.gd", "test_z.gd.uid"]:
                (root / path).touch()
            self.assertEqual([p.relative_to(root).as_posix() for p in discover(root)],
                             ["module/test_a.gd", "test_z.gd"])

    def test_fail_closed(self):
        self.assertIsNone(validate("DRIVE3D_TEST_OK\n", 0, "DRIVE3D_TEST_OK"))
        for output, status in [
            ("DRIVE3D_TEST_OK\n", 1),
            ("SCRIPT ERROR: invalid call\nDRIVE3D_TEST_OK\n", 0),
            ("\x1b[31mERROR:\x1b[0m broken\nDRIVE3D_TEST_OK\n", 0),
            ("prefix DRIVE3D_TEST_OK\n", 0),
            ("", 0),
        ]:
            self.assertIsNotNone(validate(output, status, "DRIVE3D_TEST_OK"))

    def test_subprocess_timeout(self):
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "timeout.log"
            self.assertFalse(run([sys.executable, "-c", "import time; time.sleep(5)"],
                                 log, timeout=1))
            self.assertIn("timed out", log.read_text())


if __name__ == "__main__":
    unittest.main()
