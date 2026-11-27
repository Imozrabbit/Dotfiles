#!/usr/bin/env python3
"""Read ChatGPT workspace quota with local credentials."""

import base64
import fcntl
import http.client
import json
import os
import re
import secrets
import stat
import sys
import time
import urllib.error
import urllib.request
from decimal import Decimal, InvalidOperation
from email.utils import mktime_tz, parsedate_tz
from http.cookies import CookieError, SimpleCookie
from pathlib import Path


AUTH_PATH = Path(__file__).resolve().parents[1] / "api/openai.json"
PLANS = ("plus", "business")
USAGE_URL = "https://chatgpt.com/backend-api/wham/usage"
SESSION_URL = "https://chatgpt.com/api/auth/session"
SESSION_COOKIE = "__Secure-next-auth.session-token"
SESSION_NAME = re.compile(re.escape(SESSION_COOKIE) + r"(?:\.[0-9]+)?")
MAX_BYTES = 131072


class QuotaError(Exception):
    pass


class Unauthorized(QuotaError):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def normalize_usage(payload, fetched_at):
    limit = payload.get("rate_limit") if isinstance(payload, dict) else None
    if not isinstance(limit, dict) or not isinstance(limit.get("allowed"), bool) or not isinstance(limit.get("limit_reached"), bool):
        raise QuotaError("Unexpected OpenAI quota response")
    windows = {}
    for key in ("primary_window", "secondary_window"):
        window = limit.get(key)
        if window is None:
            continue
        if not isinstance(window, dict):
            raise QuotaError("Unexpected OpenAI quota window")
        duration = window.get("limit_window_seconds")
        if duration not in (18000, 604800):
            continue
        used = window.get("used_percent")
        if isinstance(used, Decimal):
            used = float(used)
        reset = window.get("reset_at")
        if type(used) not in (int, float) or not 0 <= used <= sys.float_info.max:
            raise QuotaError("Invalid OpenAI usage percentage")
        if reset is not None and (type(reset) is not int or reset < 0):
            raise QuotaError("Invalid OpenAI reset time")
        windows[duration] = {"usedPercent": used, "resetAt": reset * 1000 if reset is not None else None}
    if not windows:
        raise QuotaError("Five-hour and weekly quotas unavailable")
    resets = payload.get("rate_limit_reset_credits")
    count = resets.get("available_count") if isinstance(resets, dict) else None
    if type(count) is not int or not 0 <= count <= 9007199254740991:
        count = None
    credits = payload.get("credits")
    balance = credits.get("balance") if isinstance(credits, dict) else None
    try:
        balance = Decimal(str(balance))
        balance = int(balance) if balance.is_finite() and 0 <= balance <= 9007199254740991 else None
    except InvalidOperation:
        balance = None
    return {
        "allowed": limit["allowed"],
        "limitReached": limit["limit_reached"],
        "fiveHour": windows.get(18000),
        "weekly": windows.get(604800),
        "bankedResets": count,
        "creditBalance": balance,
        "fetchedAt": fetched_at,
    }


def private_directory(info):
    return info.st_uid == os.getuid() and not info.st_mode & 0o022


def read_auth(directory, filename):
    try:
        flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        with os.fdopen(os.open(filename, flags, dir_fd=directory), "rb") as source:
            info = os.fstat(source.fileno())
            if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                    or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1):
                raise QuotaError("OpenAI credentials must be an owner-only regular file (mode 600)")
            raw = source.read(MAX_BYTES + 1)
    except FileNotFoundError:
        raise QuotaError("OpenAI credentials not found: api/openai.json") from None
    except OSError:
        raise QuotaError("Cannot read OpenAI credentials: api/openai.json") from None
    try:
        data = json.loads(raw) if len(raw) <= MAX_BYTES else None
    except (ValueError, RecursionError):
        data = None
    if not isinstance(data, dict):
        raise QuotaError("Invalid OpenAI credentials JSON: api/openai.json")
    return data, raw


def valid_token(value):
    return isinstance(value, str) and len(value) <= 32768 and re.fullmatch(r"[A-Za-z0-9._~+/-]+=*", value) is not None


def selected_auth(data, plan):
    auth = data.get(plan)
    if not isinstance(auth, dict):
        raise QuotaError(f"Missing {plan} entry in api/openai.json")
    account = auth.get("accountId")
    if not isinstance(account, str) or re.fullmatch(r"[A-Za-z0-9_-]{1,128}", account) is None:
        raise QuotaError(f"Invalid {plan} accountId in api/openai.json")
    token = auth.get("accessToken")
    if token not in (None, "") and not valid_token(token):
        raise QuotaError(f"Invalid {plan} accessToken in api/openai.json")
    return auth


def token_expired(token):
    # Unverified JWT expiry is a refresh hint, never proof of identity.
    parts = token.split(".")
    if len(parts) != 3:
        return False
    try:
        claims = json.loads(base64.urlsafe_b64decode(parts[1] + "=" * (-len(parts[1]) % 4)))
    except (ValueError, RecursionError):
        return False
    expiry = claims.get("exp") if isinstance(claims, dict) else None
    return type(expiry) in (int, float) and expiry <= time.time()


def request_json(url, auth_headers, operation):
    request = urllib.request.Request(url, method="GET", headers={
        "Accept": "application/json", "User-Agent": "quickshell-openai-usage/0.1", **auth_headers,
    })
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
        with opener.open(request, timeout=10) as response:
            raw = response.read(MAX_BYTES + 1)
            headers = response.headers
    except urllib.error.HTTPError as error:
        error.close()
        failure = Unauthorized if error.code == 401 else QuotaError
        raise failure(f"{operation} failed (HTTP {error.code})") from None
    except (OSError, ValueError, http.client.HTTPException):
        raise QuotaError(f"{operation} could not reach ChatGPT") from None
    if len(raw) > MAX_BYTES:
        raise QuotaError(f"{operation} response is too large")
    try:
        payload = json.loads(raw, parse_float=Decimal)
    except (ValueError, InvalidOperation, RecursionError):
        payload = None
    if not isinstance(payload, dict):
        raise QuotaError(f"Invalid {operation} response")
    return payload, headers


def fetch_usage(auth, plan, *, require_account=False):
    payload, _ = request_json(USAGE_URL, {
        "Authorization": "Bearer " + auth["accessToken"],
        "ChatGPT-Account-Id": auth["accountId"],
    }, "OpenAI quota request")
    account = payload.get("account_id")
    if (require_account or account is not None) and account != auth["accountId"]:
        raise QuotaError("OpenAI quota response did not verify the configured account")
    return {"plan": plan, **normalize_usage(payload, int(time.time() * 1000))}


def cached_usage(auth, plan):
    token = auth.get("accessToken")
    if token and not token_expired(token):
        try:
            return fetch_usage(auth, plan)
        except Unauthorized:
            pass
    return None


def cookie_header(cookies):
    if not isinstance(cookies, dict) or not 1 <= len(cookies) <= 16:
        raise QuotaError("Invalid sessionCookies in api/openai.json")
    names = cookies.keys() - {"_account"}
    ordered = [SESSION_COOKIE] if names == {SESSION_COOKIE} else [f"{SESSION_COOKIE}.{i}" for i in range(len(names))]
    if not ordered or names != set(ordered):
        raise QuotaError("Include the complete ChatGPT session cookie in api/openai.json")
    if any(not isinstance(value, str) or not 1 <= len(value) <= 4096
           or any(not 33 <= ord(char) <= 126 or char in '";,\\' for char in value)
           for value in cookies.values()):
        raise QuotaError("Invalid ChatGPT session cookie value")
    if "_account" in cookies:
        ordered.append("_account")
    return "; ".join(f"{name}={cookies[name]}" for name in ordered)


def cookie_expired(cookie):
    try:
        if cookie["max-age"]:
            return int(cookie["max-age"]) <= 0
    except ValueError:
        pass
    try:
        expires = parsedate_tz(cookie["expires"])
        return expires is not None and mktime_tz(expires) <= time.time()
    except (ValueError, OverflowError):
        return False


def refreshed_cookies(cookies, headers):
    updates = {}
    for header in headers.get_all("Set-Cookie", ()):
        parsed = SimpleCookie()
        try:
            parsed.load(header)
        except CookieError:
            continue
        for name, cookie in parsed.items():
            if SESSION_NAME.fullmatch(name) or name == "_account":
                updates[name] = cookie.value if not cookie_expired(cookie) else ""

    live = {name for name, value in updates.items() if value} - {"_account"}
    renewed = dict(cookies)
    # A change of cookie format must not leave the old family alongside it.
    if SESSION_COOKIE in live:
        renewed = {name: value for name, value in renewed.items() if not name.startswith(SESSION_COOKIE + ".")}
    elif live:
        renewed.pop(SESSION_COOKIE, None)
    for name, value in updates.items():
        if value:
            renewed[name] = value
        else:
            renewed.pop(name, None)
    cookie_header(renewed)
    return renewed


def refresh_session(auth):
    cookies = auth.get("sessionCookies")
    if cookies is None:
        raise QuotaError("OpenAI token missing, expired or rejected; update api/openai.json")
    payload, headers = request_json(SESSION_URL, {"Cookie": cookie_header(cookies)}, "ChatGPT session refresh")
    token = payload.get("accessToken")
    if not valid_token(token) or token_expired(token):
        raise QuotaError("ChatGPT session returned no usable token; update api/openai.json")
    account = payload.get("account")
    account_id = account.get("id") if isinstance(account, dict) else None
    if account_id is not None and account_id != auth["accountId"]:
        raise QuotaError("ChatGPT session account does not match the configured account")
    return {**auth, "accessToken": token, "sessionCookies": refreshed_cookies(cookies, headers)}, account_id is not None


def save_auth(directory, path, target, data, original):
    filename = target.name
    temporary = f".{filename}.{secrets.token_hex(8)}"
    try:
        fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=directory)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as output:
                os.fchmod(output.fileno(), 0o600)
                json.dump(data, output, indent=2)
                output.write("\n")
                output.flush()
                os.fsync(output.fileno())
            if path.resolve(strict=True) != target or read_auth(directory, filename)[1] != original:
                raise QuotaError("OpenAI credentials changed during refresh; retry")
            os.replace(temporary, filename, src_dir_fd=directory, dst_dir_fd=directory)
            os.fsync(directory)
        finally:
            try:
                os.unlink(temporary, dir_fd=directory)
            except FileNotFoundError:
                pass
    except (OSError, RuntimeError):
        raise QuotaError("Cannot save renewed OpenAI credentials: api/openai.json") from None


def collect_usage(plan, path=AUTH_PATH):
    if plan not in PLANS:
        raise QuotaError("Select the OpenAI plan: plus or business")
    try:
        target = path.resolve(strict=True)
        if not private_directory(path.parent.stat()):
            raise QuotaError("OpenAI credentials directories must be writable only by their owner")
        directory = os.open(target.parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    except FileNotFoundError:
        raise QuotaError("OpenAI credentials not found: api/openai.json") from None
    except (OSError, RuntimeError):
        raise QuotaError("Cannot open the OpenAI credentials directory") from None
    try:
        if not private_directory(os.fstat(directory)):
            raise QuotaError("OpenAI credentials directories must be writable only by their owner")
        data, _ = read_auth(directory, target.name)
        auth = selected_auth(data, plan)
        snapshot = cached_usage(auth, plan)
        if snapshot is not None:
            return snapshot

        try:
            # Lock the shared directory inode, not the file replaced on every renewal.
            fcntl.flock(directory, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise QuotaError("OpenAI credentials are being refreshed; retry shortly") from None
        except OSError:
            raise QuotaError("Cannot lock the OpenAI credentials directory") from None
        data, original = read_auth(directory, target.name)
        latest = selected_auth(data, plan)
        if any(latest.get(key) != auth.get(key) for key in ("accountId", "accessToken")):
            snapshot = cached_usage(latest, plan)
            if snapshot is not None:
                return snapshot
        renewed, account_verified = refresh_session(latest)
        snapshot = fetch_usage(renewed, plan, require_account=not account_verified)
        data[plan] = renewed
        save_auth(directory, path, target, data, original)
        return snapshot
    finally:
        os.close(directory)


def main():
    try:
        if len(sys.argv) != 2:
            raise QuotaError("Select the OpenAI plan: plus or business")
        result = collect_usage(sys.argv[1])
    except QuotaError as error:
        print(str(error), file=sys.stderr)
        return 1
    except Exception:
        print("OpenAI quota collection failed", file=sys.stderr)
        return 1
    print(json.dumps(result, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
