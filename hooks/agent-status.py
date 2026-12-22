#!/usr/bin/env python3
"""Report an AI agent's state for its window, for Better Layouts' badges.

    agent-status.py <agent> <working|blocked|question|done|end> [pid]

Called by the agent's hooks (see install-agent-hooks.py). The window is the
Hyprland client whose process is an ancestor of the hook (or of pid). States
go to ~/.local/state/omarchy/ai-agents.json as {address: {agent: {state,
time}}}; any bar widget may read the same file.
"""
import fcntl
import json
import os
import subprocess
import sys
import tempfile
import time

STATE_DIR = os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")) + "/omarchy"
STATE_FILE = STATE_DIR + "/ai-agents.json"
LOCK_FILE = STATE_FILE + ".lock"
MAX_AGE = 4 * 60 * 60


def process_chain(pid):
    result = []
    seen = set()
    for _ in range(32):
        if pid <= 1 or pid in seen:
            break
        result.append(pid)
        seen.add(pid)
        try:
            pid = int(subprocess.check_output(["ps", "-o", "ppid=", "-p", str(pid)], text=True).strip())
        except (ValueError, subprocess.SubprocessError):
            break
    return result


# Claude Code's Notification hook also fires when it has been idle, waiting
# for the next prompt (about a minute after it finished), and after a login:
# neither is a question, so a finished task keeps its "done".
NOT_A_QUESTION = {"idle_prompt", "auth_success"}
# A question for you rather than a permission: shown as "?" instead of "!".
QUESTION = {"elicitation_dialog"}
# A permission notification this soon after a question is about the question.
QUESTION_HOLD = 15


def hook_input():
    """The JSON the agent passes on stdin, if any (Claude Code and Codex do)."""
    try:
        if sys.stdin is None or sys.stdin.isatty():
            return {}
        value = json.loads(sys.stdin.read() or "{}")
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def main():
    if len(sys.argv) < 3:
        return 0
    agent, state = sys.argv[1:3]
    if state not in {"working", "blocked", "question", "done", "end"}:
        return 0
    if state == "blocked":
        data = hook_input()
        kind = str(data.get("notification_type") or "")
        message = str(data.get("message") or "").lower()
        if kind in NOT_A_QUESTION or (not kind and "waiting for your input" in message):
            return 0
        if kind in QUESTION or "askuserquestion" in message.replace(" ", ""):
            state = "question"
    pid = int(sys.argv[3]) if len(sys.argv) > 3 else os.getppid()
    chain = set(process_chain(pid))
    try:
        clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"], text=True, timeout=2))
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return 0
    client = next((c for c in clients if int(c.get("pid", 0)) in chain), None)
    if not client or not client.get("address"):
        return 0

    os.makedirs(STATE_DIR, exist_ok=True)
    with open(LOCK_FILE, "a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            with open(STATE_FILE, encoding="utf-8") as handle:
                entries = json.load(handle)
        except (OSError, json.JSONDecodeError):
            entries = {}
        now = time.time()
        entries = {address: {name: item for name, item in agents.items()
                             if now - float(item.get("time", 0)) < MAX_AGE}
                   for address, agents in entries.items()}
        address = str(client["address"])
        agents = entries.setdefault(address, {})
        if state == "end":
            agents.pop(agent, None)
            if not agents:
                entries.pop(address, None)
        else:
            previous = agents.get(agent, {})
            if (state == "blocked" and previous.get("state") == "question"
                    and now - float(previous.get("time", 0)) < QUESTION_HOLD):
                state = "question"
            agents[agent] = {"state": state, "time": now}
        fd, tmp = tempfile.mkstemp(prefix=".ai-agents.", dir=STATE_DIR)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(entries, handle)
                handle.write("\n")
            os.replace(tmp, STATE_FILE)
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
