import contextlib
import hashlib
import os
import stat
import subprocess
import time
from pathlib import Path


@contextlib.contextmanager
def running_bridge(root, runtime, extra_env=None):
    repo = Path(__file__).resolve().parents[1]
    endpoint = runtime / "obsidian-companion" / (
        hashlib.sha256(os.fsencode(str(root.resolve()))).hexdigest()[:24] + ".sock"
    )
    process = subprocess.Popen(
        ["node", str(repo / "tests" / "fixtures" / "bridge_test_server.js"),
         str(root), str(repo / "obsidian-bridge" / "plugin" / "main.js")],
        env={**os.environ, "XDG_RUNTIME_DIR": str(runtime), **(extra_env or {})},
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    )
    try:
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            if process.poll() is not None:
                raise RuntimeError(f"Bridge fixture exited: {process.stderr.read()}")
            try:
                metadata = endpoint.lstat()
                if stat.S_ISSOCK(metadata.st_mode) and not metadata.st_mode & 0o077:
                    break
            except FileNotFoundError:
                pass
            time.sleep(0.02)
        else:
            raise RuntimeError("Bridge fixture did not start")
        yield endpoint
    finally:
        if process.poll() is None:
            process.terminate()
        process.communicate(timeout=5)
