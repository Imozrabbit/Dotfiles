#!/usr/bin/env python3
"""Read OpenCode Go subscription usage using the local usage-only API key."""

import json
import math
import os
import stat
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path


DEFAULT_KEY_PATH = Path(__file__).resolve().parents[1] / "api" / "go-usage.key"
USAGE_URL = "https://opencode.ai/inference/go/v1/usage"


class QuotaError(Exception):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def read_key(path=None):
    path = Path(path or DEFAULT_KEY_PATH)
    try:
        info = path.stat(follow_symlinks=False)
    except FileNotFoundError:
        raise QuotaError("OpenCode Go usage key not found") from None
    except OSError:
        raise QuotaError("Cannot read OpenCode Go usage key") from None
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise QuotaError("OpenCode Go usage key must be a private regular file")
    try:
        key = path.read_text().strip()
    except OSError:
        raise QuotaError("Cannot read OpenCode Go usage key") from None
    if not key or len(key) > 4096 or any(character.isspace() for character in key):
        raise QuotaError("Invalid OpenCode Go usage key file")
    return key


def reset_time(value):
    if value is None:
        return None
    if not isinstance(value, str):
        raise ValueError()
    parsed = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return int(parsed.timestamp() * 1000)


def normalize_usage(payload, fetched_at):
    usage = payload.get("usage") if isinstance(payload, dict) else None
    if not isinstance(usage, dict):
        raise QuotaError("Unexpected OpenCode Go usage response")
    windows = {}
    statuses = []
    for source, field in (("rolling", "fiveHour"), ("weekly", "weekly"), ("monthly", "monthly")):
        window = usage.get(source)
        if window is None:
            continue
        if not isinstance(window, dict):
            raise QuotaError("Unexpected OpenCode Go usage window")
        status = window.get("status")
        percent = window.get("percent")
        if status not in ("ok", "rate-limited") or type(percent) not in (int, float) \
                or not math.isfinite(percent) or not 0 <= percent <= 100:
            raise QuotaError("Invalid OpenCode Go usage window")
        try:
            reset = reset_time(window.get("resetsAt"))
        except (TypeError, ValueError, OverflowError):
            raise QuotaError("Invalid OpenCode Go reset time") from None
        windows[field] = {"usedPercent": percent, "resetAt": reset}
        statuses.append(status)
    if not windows:
        raise QuotaError("OpenCode Go usage windows unavailable")
    limit_reached = "rate-limited" in statuses
    return {
        "provider": "go",
        "plan": "OpenCode Go",
        "allowed": not limit_reached,
        "limitReached": limit_reached,
        "fiveHour": windows.get("fiveHour"),
        "weekly": windows.get("weekly"),
        "monthly": windows.get("monthly"),
        "creditBalance": None,
        "bankedResets": None,
        "fetchedAt": fetched_at,
    }


def fetch_usage(key):
    request = urllib.request.Request(USAGE_URL, headers={
        "Authorization": "Bearer " + key,
        "Accept": "application/json",
        "User-Agent": "quickshell-opencode-go-usage/0.1",
    })
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=10) as response:
            raw = response.read(131073)
    except urllib.error.HTTPError as error:
        if error.code in (401, 403):
            raise QuotaError(f"OpenCode Go usage key rejected (HTTP {error.code})") from None
        raise QuotaError(f"OpenCode Go usage request failed (HTTP {error.code})") from None
    except (urllib.error.URLError, TimeoutError, OSError, ValueError):
        raise QuotaError("Cannot reach OpenCode Go usage service") from None
    if len(raw) > 131072:
        raise QuotaError("Unexpectedly large OpenCode Go usage response")
    try:
        payload = json.loads(raw)
    except (ValueError, UnicodeError):
        raise QuotaError("Invalid OpenCode Go usage response") from None
    return normalize_usage(payload, int(time.time() * 1000))


def main():
    try:
        result = fetch_usage(read_key())
    except QuotaError as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(result, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
