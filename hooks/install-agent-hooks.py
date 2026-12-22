#!/usr/bin/env python3
"""Add (or with --remove, take out) Better Layouts' AI agent reporters.

    install-agent-hooks.py [--remove]

Claude Code: hooks in ~/.claude/settings.json. Codex: ~/.codex/hooks.json.
Pi: a link in ~/.pi/agent/extensions/. An agent that isn't installed is
skipped. Other hooks and extensions are kept;
a hook whose command runs an agent-status.py is taken as ours and replaced.
Before the first change, each settings file is copied to
<file>.better-layouts-backup.
"""
import json
from pathlib import Path
import shutil
import sys

HOME = Path.home()
HOOKS = Path(__file__).resolve().parent
REPORTER = HOOKS / "agent-status.py"
PI_SOURCE = HOOKS / "pi-better-layouts.ts"
PI_TARGET = HOME / ".pi/agent/extensions/better-layouts.ts"
MARKER = "agent-status.py"

# event: (state, matcher). AskUserQuestion (a question with options) shows as
# "?", and goes back to working once answered.
CLAUDE_EVENTS = {
    "UserPromptSubmit": ("working", None),
    "Notification": ("blocked", None),
    "PreToolUse": ("question", "AskUserQuestion"),
    "PostToolUse": ("working", "AskUserQuestion"),
    "Stop": ("done", None),
    "SessionEnd": ("end", None),
}
CODEX_EVENTS = {
    "UserPromptSubmit": ("working", None),
    "PermissionRequest": ("blocked", None),
    "Stop": ("done", None),
    "SessionEnd": ("end", None),
}


# The settings as a dict ({} when there is no file), or None when the file
# can't be read as a JSON object: then it is left untouched.
def load(path):
    if not path.exists():
        return {}
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return value if isinstance(value, dict) else None


def remove_ours(config, event):
    hooks = config.get("hooks", {})
    if not isinstance(hooks, dict) or event not in hooks:
        return
    kept = [
        group for group in hooks[event]
        if not any(MARKER in hook.get("command", "") for hook in group.get("hooks", []))
    ]
    if kept:
        hooks[event] = kept
    else:
        hooks.pop(event, None)
    if not hooks:
        config.pop("hooks", None)


def add(config, event, command, matcher, async_run):
    handler = {"type": "command", "command": command, "timeout": 5}
    if async_run:
        handler["async"] = True
    group = {"hooks": [handler]}
    if matcher:
        group["matcher"] = matcher
    config.setdefault("hooks", {}).setdefault(event, []).append(group)


def save(path, config):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        backup = path.with_name(path.name + ".better-layouts-backup")
        if not backup.exists():
            shutil.copy2(path, backup)
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")


def update(path, agent, events, async_run, remove):
    # An agent that isn't installed (no ~/.claude, ~/.codex) is left alone.
    if not path.parent.is_dir() or (remove and not path.exists()):
        return
    config = load(path)
    if config is None:
        print(f"Not changed, it isn't valid JSON: {path}", file=sys.stderr)
        return
    for event in set(events) | {"PostToolUse", "PreToolUse"}:
        remove_ours(config, event)
    if not remove:
        for event, (state, matcher) in events.items():
            add(config, event, f"{REPORTER} {agent} {state}", matcher, async_run)
    save(path, config)


def update_pi(remove):
    target = PI_TARGET
    ours = target.is_symlink() and target.resolve() == PI_SOURCE.resolve()
    if remove:
        if ours:
            target.unlink()
        return 0
    if ours or not target.parent.parent.is_dir():
        return 0
    if target.exists() or target.is_symlink():
        print(f"Keeping the existing Pi extension: {target}", file=sys.stderr)
        return 1
    target.parent.mkdir(parents=True, exist_ok=True)
    target.symlink_to(PI_SOURCE)
    return 0


def main():
    remove = sys.argv[1:] == ["--remove"]
    if sys.argv[1:] and not remove:
        print("Usage: install-agent-hooks.py [--remove]", file=sys.stderr)
        return 2
    if not REPORTER.is_file():
        print(f"Reporter not found: {REPORTER}", file=sys.stderr)
        return 1
    update(HOME / ".claude/settings.json", "Claude", CLAUDE_EVENTS, True, remove)
    update(HOME / ".codex/hooks.json", "Codex", CODEX_EVENTS, False, remove)
    return update_pi(remove)


if __name__ == "__main__":
    raise SystemExit(main())
