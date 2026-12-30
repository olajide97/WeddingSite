"""Claude Code hooks for this repo (see .claude/settings.json).

No argument (PreToolUse on Edit|Write): refuse a write that puts a Supabase secret key or a
service_role JWT into a file, or that writes an .env / key file. The repo is public.
`status` (SessionStart): print the branch and `git status --short` as session context.
"""
import base64
import json
import os
import re
import subprocess
import sys

SECRET = re.compile(r"sb_secret_[A-Za-z0-9_-]{16,}")
JWT = re.compile(r"eyJ[A-Za-z0-9_-]+\.(eyJ[A-Za-z0-9_-]+)\.[A-Za-z0-9_-]+")
KEY_FILE = re.compile(r"(^\.env(\..+)?$)|(\.(pem|key|p12|pfx)$)", re.I)


def is_service_role(payload):
    try:
        claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
    except ValueError:
        return False
    return isinstance(claims, dict) and claims.get("role") == "service_role"


def problem(tool_input):
    name = os.path.basename(tool_input.get("file_path", ""))
    if KEY_FILE.search(name) and name != ".env.example":
        return f"{name} looks like a secrets file; this repo is public."
    text = tool_input.get("content", "") + tool_input.get("new_string", "")
    if SECRET.search(text):
        return "This adds a Supabase secret key (sb_secret_...). Only the publishable key belongs in the site."
    if any(is_service_role(m.group(1)) for m in JWT.finditer(text)):
        return "This adds a service_role key. Only the publishable key belongs in the site."
    return None


def status():
    cwd = os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
    git = lambda *a: subprocess.run(["git", *a], cwd=cwd, capture_output=True, text=True).stdout.strip()
    print(f"Git branch: {git('branch', '--show-current') or '(none)'}")
    print("git status --short:\n" + (git("status", "--short") or "(clean)"))


def main():
    if sys.argv[1:] == ["status"]:
        status()
        return 0
    reason = problem(json.load(sys.stdin).get("tool_input", {}))
    if reason:
        print(f"Blocked by .claude/hooks/guard.py: {reason}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
