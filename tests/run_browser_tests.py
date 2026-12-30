"""Run the browser tests that don't touch the database, against a local server it starts itself.

    python tests/run_browser_tests.py

Exits 0 only if every test passes. The RSVP browser test is left out on purpose: it writes
to the live Supabase project (see tests/CLAUDE.md).
"""
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PORT = 8000
BASE = f"http://127.0.0.1:{PORT}"
TESTS = ["tests/travel_budget_test.py", "tests/music_test.py"]

server = subprocess.Popen([sys.executable, "-m", "http.server", str(PORT), "--bind", "127.0.0.1"],
                          cwd=ROOT, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    for _ in range(50):   # wait up to 5s for the server to answer
        try:
            urllib.request.urlopen(BASE, timeout=1)
            break
        except OSError:
            time.sleep(0.1)
    else:
        sys.exit(f"server did not start on port {PORT} (is it already in use?)")
    failed = [t for t in TESTS if subprocess.run([sys.executable, t, BASE], cwd=ROOT).returncode]
finally:
    server.terminate()

print("\nall browser tests passed" if not failed else f"\nFAILED: {', '.join(failed)}")
sys.exit(1 if failed else 0)
