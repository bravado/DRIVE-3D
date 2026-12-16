"""Discover independent headless SceneTree suites in stable path order."""
import argparse
from pathlib import Path
import sys
from run_checked import run

ROOT = Path(__file__).resolve().parents[1]


def discover(root):
    return sorted(p for p in root.rglob("test_*.gd") if p.is_file())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--suite", help="exact project-relative test path")
    args = parser.parse_args()
    suites = discover(ROOT / "tests")
    if args.suite:
        suites = [p for p in suites if p.relative_to(ROOT).as_posix() == args.suite]
    if not suites:
        print("No matching regression suites", file=sys.stderr)
        return 1
    failed = []
    for path in suites:
        rel = path.relative_to(ROOT).as_posix()
        print(f"RUN {rel}", flush=True)
        # Fixed frame pacing runs the long physical transmission experiment
        # faster than real time without changing the 60 Hz simulation delta.
        pacing = ["--fixed-fps", "60"] if path.name == "test_transmission.gd" or path.parent.name == "stunts" else []
        if not run([args.godot, "--headless", *pacing, "--path", str(ROOT),
                    "--script", "res://" + rel],
                   ROOT / "build/logs/suites" / (rel + ".log"),
                   "DRIVE3D_TEST_OK", timeout=120):
            failed.append(rel)
    print(f"DRIVE3D_SUITES total={len(suites)} failed={len(failed)}")
    if failed:
        print("\n".join(failed), file=sys.stderr)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
