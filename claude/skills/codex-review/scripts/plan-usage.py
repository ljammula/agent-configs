#!/usr/bin/env python3
"""Print the ChatGPT plan's 5-hour usage as an integer percent, asking the Codex app server.

`codex app-server` answers `account/rateLimits/read` without spending any usage. Prints 100 when
the plan says ordinary usage is not allowed (the limit is reached), 0 when the window has already
reset, else `primary.usedPercent`. Exit 1, printing nothing, when the answer cannot be read.
Uses the Codex login in CODEX_HOME (default ~/.codex). Stdlib only.
"""
import json
import os
import select
import subprocess
import sys
import time

TIMEOUT_S = float(os.environ.get("PLAN_USAGE_TIMEOUT", "20"))


def read_limits(codex="codex"):
    try:
        proc = subprocess.Popen([codex, "app-server"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, text=True)
    except OSError:
        return None
    try:
        for msg in (
            {"jsonrpc": "2.0", "id": 1, "method": "initialize",
             "params": {"clientInfo": {"name": "codex-guard", "version": "1"}}},
            {"jsonrpc": "2.0", "method": "initialized", "params": {}},
            {"jsonrpc": "2.0", "id": 2, "method": "account/rateLimits/read", "params": {}},
        ):
            proc.stdin.write(json.dumps(msg) + "\n")
        proc.stdin.flush()
        end = time.time() + TIMEOUT_S
        while time.time() < end:
            ready, _, _ = select.select([proc.stdout], [], [], 1)
            if not ready:
                continue
            line = proc.stdout.readline()
            if not line:
                return None
            try:
                reply = json.loads(line)
            except ValueError:
                continue
            if reply.get("id") == 2:
                return reply.get("result")
        return None
    finally:
        proc.kill()


def used_percent(result, now):
    """The percent to act on, or None when `result` does not say."""
    if not isinstance(result, dict):
        return None
    if result.get("ordinaryUsageAllowed") is False:
        return 100
    primary = (result.get("rateLimits") or {}).get("primary")
    if not isinstance(primary, dict):
        return None
    used, resets = primary.get("usedPercent"), primary.get("resetsAt")
    if isinstance(used, bool) or not isinstance(used, (int, float)):
        return None
    if isinstance(resets, (int, float)) and not isinstance(resets, bool) and resets < now:
        return 0
    return int(used)


def main():
    value = used_percent(read_limits(), time.time())
    if value is None:
        return 1
    print(value)
    return 0


if __name__ == "__main__":
    sys.exit(main())
