"""Copy the addon alone into a blank consumer project and import it."""
import argparse
from pathlib import Path
import shutil
import tempfile
import sys
from run_checked import run

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="drive3d-consumer-") as directory:
        project = Path(directory)
        shutil.copytree(ROOT / "addons/drive3d", project / "addons/drive3d")
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Consumer"\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/drive3d/plugin.cfg")\n',
            encoding="utf-8")
        if not run([args.godot, "--headless", "--path", directory, "--import"],
                   ROOT / "build/logs/blank-addon.log"):
            return False
        # Only the public API consumer scripts are added after the blank import.
        shutil.copytree(ROOT / "demos/contracts", project / "demos/contracts")
        if not run([args.godot, "--headless", "--path", directory, "--import"],
                   ROOT / "build/logs/consumer-import.log"):
            return False
        return run([args.godot, "--headless", "--path", directory, "--script",
                    "res://demos/contracts/run.gd"],
                   ROOT / "build/logs/consumer-run.log", "DRIVE3D_TEST_OK")


if __name__ == "__main__":
    sys.exit(0 if main() else 1)
