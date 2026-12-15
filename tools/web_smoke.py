"""Serve the built Web game on an ephemeral loopback port for Chromium."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import os
import subprocess
import threading

ROOT = Path(__file__).resolve().parents[1]

if __name__ == "__main__":
    handler = partial(SimpleHTTPRequestHandler, directory=str(ROOT / "build/web"))
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            env = dict(os.environ, DRIVE3D_WEB_URL=f"http://127.0.0.1:{server.server_port}/")
            result = subprocess.run(["node", "ci/browser-smoke.mjs"],
                                    cwd=ROOT, env=env, timeout=240)
        finally:
            server.shutdown()
            worker.join()
    raise SystemExit(result.returncode)
