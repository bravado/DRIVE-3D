"""Run a bounded process, preserve its log, and reject silent Godot errors."""
import argparse
from pathlib import Path
import re
import subprocess
import sys

ERROR = re.compile(r"^\s*(?:SCRIPT ERROR:|ERROR:|Parse Error:|Parser Error:)", re.I | re.M)
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


def validate(output, returncode, marker=None):
    clean = ANSI.sub("", output)
    if returncode != 0:
        return f"process exited {returncode}"
    if ERROR.search(clean):
        return "Godot error in output"
    if marker and marker not in clean.splitlines():
        return f"missing exact marker {marker}"
    return None


def run(command, log, marker=None, timeout=120):
    log = Path(log)
    log.parent.mkdir(parents=True, exist_ok=True)
    try:
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, encoding="utf-8", errors="replace", timeout=timeout)
        output, code = result.stdout, result.returncode
    except subprocess.TimeoutExpired as exc:
        output = (exc.stdout or b"")
        if isinstance(output, bytes):
            output = output.decode("utf-8", errors="replace")
        output += "\nERROR: process timed out\n"
        code = 124
    except OSError as exc:
        output, code = f"ERROR: {exc}\n", 127
    log.write_text(output, encoding="utf-8")
    print(output, end="", flush=True)
    problem = validate(output, code, marker)
    if problem:
        print(f"{log}: {problem}", file=sys.stderr)
    return not problem


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--log", required=True)
    parser.add_argument("--marker")
    parser.add_argument("--timeout", type=int, default=120)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        parser.error("command required")
    sys.exit(0 if run(command, args.log, args.marker, args.timeout) else 1)
