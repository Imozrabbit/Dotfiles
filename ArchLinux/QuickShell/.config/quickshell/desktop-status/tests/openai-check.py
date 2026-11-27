#!/usr/bin/env python3
"""OpenAI quota checks using synthetic files and mocked HTTP only."""

import fcntl
import json
import os
from email.message import Message
from io import BytesIO
from pathlib import Path
import runpy
import subprocess
from tempfile import TemporaryDirectory
from urllib.error import HTTPError
from urllib.response import addinfourl
from unittest.mock import patch


SESSION_COOKIE = "__Secure-next-auth.session-token"
USAGE_URL = "https://chatgpt.com/backend-api/wham/usage"
SESSION_URL = "https://chatgpt.com/api/auth/session"


def response(payload, *cookies):
    result = BytesIO(json.dumps(payload).encode())
    result.headers = Message()
    for cookie in cookies:
        result.headers.add_header("Set-Cookie", cookie)
    return result


def http_error(url, code):
    return HTTPError(url, code, "fixture detail", None, BytesIO(b"private fixture body"))


def requests(opened):
    for call in opened.call_args_list:
        request = call.args[0]
        assert request.get_method() == "GET"
        headers = {key.lower(): value for key, value in request.header_items()}
        yield (request.full_url, headers.get("authorization"),
               headers.get("chatgpt-account-id"), headers.get("cookie"))


def credentials_checks(module, directory, usage):
    collect = module.get("collect_usage")
    assert callable(collect), "Collector must accept a plan and a private credential file"
    error = module["QuotaError"]
    api = directory / "api"
    vault = directory / "vault"
    api.mkdir()
    vault.mkdir(mode=0o700)
    path = api / "openai.json"
    target = vault / "openai.json"
    path.symlink_to(target)
    plus = {"accountId": "plus-fixture", "accessToken": "plus-token"}
    business = {"accountId": "business-fixture", "accessToken": "business-token"}
    usage = {**usage, "account_id": "plus-fixture", "plan_type": "untrusted fixture"}

    def store(entry=plus):
        target.write_text(json.dumps({"plus": entry, "business": business}))
        target.chmod(0o600)
        return target.read_bytes()

    def reject(plan="plus"):
        try:
            collect(plan, path)
        except error as failure:
            assert "private fixture body" not in str(failure)
            assert "fixture detail" not in str(failure)
        else:
            raise AssertionError("Unsafe credentials or response accepted")

    before = store()
    with patch("urllib.request.OpenerDirector.open", return_value=response({
        **usage, "account_id": "business-fixture",
    })) as opened:
        assert collect("business", path)["plan"] == "business"
        assert list(requests(opened)) == [(USAGE_URL, "Bearer business-token", "business-fixture", None)]
    assert target.read_bytes() == before, "A normal lookup must not rewrite credentials"

    # 401 must renew once, verify through WHAM if identity is absent, and
    # atomically rotate from an unchunked cookie to a complete chunked family.
    stale = {**plus, "sessionCookies": {SESSION_COOKIE: "stale-cookie", "_account": "old-account"}}
    store(stale)
    old_inode = target.stat().st_ino
    with patch("urllib.request.OpenerDirector.open", side_effect=[
        http_error(USAGE_URL, 401),
        response({"accessToken": "new-token"}, f"{SESSION_COOKIE}=; Max-Age=0",
                 f"{SESSION_COOKIE}.1=new-one", f"{SESSION_COOKIE}.0=new-zero",
                 "_account=new-account", "unrelated=ignore"),
        response(usage),
    ]) as opened:
        assert collect("plus", path)["plan"] == "plus"
        assert list(requests(opened)) == [
            (USAGE_URL, "Bearer plus-token", "plus-fixture", None),
            (SESSION_URL, None, None, f"{SESSION_COOKIE}=stale-cookie; _account=old-account"),
            (USAGE_URL, "Bearer new-token", "plus-fixture", None),
        ]
    saved = json.loads(target.read_text())
    assert saved["plus"] == {
        "accountId": "plus-fixture", "accessToken": "new-token",
        "sessionCookies": {f"{SESSION_COOKIE}.0": "new-zero",
                           f"{SESSION_COOKIE}.1": "new-one", "_account": "new-account"},
    }
    assert saved["business"] == business
    assert path.is_symlink() and target.stat().st_ino != old_inode
    assert target.stat().st_mode & 0o777 == 0o600

    # Missing and locally expired JWTs go straight to session renewal.
    for token in (None, "fixture.eyJleHAiOjF9.signature"):
        store({**saved["plus"], "accessToken": token})
        with patch("urllib.request.OpenerDirector.open", side_effect=[
            response({"accessToken": "new-token", "account": {"id": "plus-fixture"}},
                     f"{SESSION_COOKIE}=single", "_account=; Max-Age=-1"),
            response({**usage, "account_id": None}),
        ]) as opened:
            assert collect("plus", path)["allowed"]
            assert list(requests(opened))[0] == (
                SESSION_URL, None, None, f"{SESSION_COOKIE}.0=new-zero; {SESSION_COOKIE}.1=new-one; _account=new-account",
            )
            assert opened.call_count == 2
        assert json.loads(target.read_text())["plus"]["sessionCookies"] == {SESSION_COOKIE: "single"}

    # Session rejection, bad token, mismatched session or usage identities,
    # and incomplete rotations must never persist any credential changes.
    before = store({**stale, "accessToken": ""})
    for replies in (
        [http_error(SESSION_URL, 401)],
        [response({"accessToken": "bad\nvalue"})],
        [response({"accessToken": "new-token", "account": {"id": "other-workspace"}})],
        [response({"accessToken": "new-token"}), response({**usage, "account_id": "other-workspace"})],
        [response({"accessToken": "new-token"}), response({**usage, "account_id": None})],
        [response({"accessToken": "new-token"}, f"{SESSION_COOKIE}.2=gap")],
        [response({"accessToken": "new-token", "account": {"id": "plus-fixture"}}),
         http_error(USAGE_URL, 401)],
    ):
        with patch("urllib.request.OpenerDirector.open", side_effect=replies) as opened:
            reject()
            assert opened.call_count == len(replies)
        assert target.read_bytes() == before

    for entry in (
        None, {"accountId": "invalid\r\nid"}, {**plus, "accessToken": "invalid\nheader"},
        {"accountId": "plus-fixture"},
        *({"accountId": "plus-fixture", "sessionCookies": cookies} for cookies in (
            {f"{SESSION_COOKIE}.1": "no-zero"}, {f"{SESSION_COOKIE}.0": "zero", f"{SESSION_COOKIE}.2": "gap"},
            {SESSION_COOKIE: "single", f"{SESSION_COOKIE}.0": "mixed"},
            {SESSION_COOKIE: "value", "other": "not allowed"}, {SESSION_COOKIE: "part; other=value"},
        )),
    ):
        store(entry)
        with patch("urllib.request.OpenerDirector.open", side_effect=AssertionError("Network forbidden")):
            reject()
    store(stale)
    with patch("urllib.request.OpenerDirector.open", side_effect=AssertionError("Network forbidden")):
        reject("unknown")
        target.chmod(0o640)
        reject()
        target.chmod(0o600)
        vault.chmod(0o770)
        reject()
        vault.chmod(0o700)
        target.write_text("{not-json")
        reject()
        target.unlink()
        reject()
        os.mkfifo(target, 0o600)
        reject()
        target.unlink()

    # The lock belongs to the resolved target directory, not the link.
    before = store({**stale, "accessToken": ""})
    fd = os.open(vault, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        with patch("urllib.request.OpenerDirector.open", side_effect=AssertionError("Network forbidden")):
            reject()
    finally:
        os.close(fd)
    assert target.read_bytes() == before

    # Preserve a manual edit made after renewal begins. Do not leave a temp file.
    edited = {"plus": {**stale, "accessToken": ""}, "business": {**business, "accessToken": "edited"}}

    def manual_edit(request, **_):
        if request.full_url == SESSION_URL:
            target.write_text(json.dumps(edited))
            return response({"accessToken": "new-token", "account": {"id": "plus-fixture"}})
        return response(usage)

    with patch("urllib.request.OpenerDirector.open", side_effect=manual_edit):
        reject()
    assert json.loads(target.read_text()) == edited
    assert list(vault.iterdir()) == [target]

    # Exercise urllib redirect handling with fake HTTPS transport, not a fake opener.
    for entry, url in ((plus, USAGE_URL), ({**stale, "accessToken": None}, SESSION_URL)):
        store(entry)
        headers = Message()
        headers["Location"] = "https://elsewhere.invalid/"
        redirect = addinfourl(BytesIO(b""), headers, url, code=302)
        redirect.msg = "Found"
        with patch("urllib.request.HTTPSHandler.https_open", return_value=redirect) as transport:
            reject()
            assert transport.call_count == 1
    print("PASS: selected credentials, renewal and identity, rotations, redirect refusal, atomic private-file handling")


def check():
    root = Path(__file__).resolve().parents[1]
    module = runpy.run_path(str(root / "scripts/openai_usage.py"))
    normalize = module["normalize_usage"]
    payload = {
        "rate_limit": {"allowed": True, "limit_reached": False, "primary_window": {
            "limit_window_seconds": 18000, "used_percent": 18, "reset_at": 1800005040,
        }},
        "rate_limit_reset_credits": {"available_count": 2},
    }
    tmp = root / "tmp/openai-quota"
    tmp.mkdir(parents=True, exist_ok=True, mode=0o700)
    with TemporaryDirectory(prefix="credentials-", dir=tmp) as directory:
        credentials_checks(module, Path(directory), payload)
    for balance, expected in (
        ("1286.4038225000", 1286), ("1286.999999999999999999", 1286),
        (1286, 1286), (1286.4, 1286), ("1", 1), ("0.999", 0), ("0", 0),
        ("9007199254740991", 9007199254740991),
        (None, None), (True, None), ([], None), ({}, None), ("", None),
        ("invalid", None), ("NaN", None), ("Infinity", None), ("-1", None),
        ("9007199254740992", None), ("1e999999999", None),
    ):
        payload["credits"] = {"balance": balance}
        result = normalize(payload, 1800000000000)
        assert result.get("creditBalance") == expected, (balance, result)
        assert result["fiveHour"]["usedPercent"] == 18
        assert result["bankedResets"] == 2, "Reset credits are separate from balance"

    for credits in (None, [], "invalid", {}):
        payload["credits"] = credits
        assert normalize(payload, 1800000000000)["creditBalance"] is None
    del payload["credits"]
    result = normalize(payload, 1800000000000)
    assert result["creditBalance"] is None

    code = r'''
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const context = {};
vm.runInNewContext(fs.readFileSync('services/OpenAiUsage.js', 'utf8'), context);
const base = JSON.parse(fs.readFileSync(0, 'utf8'));
for (const [balance, expected] of [
    [undefined, null], [null, null], [0, 0], [1, 1], [1286, 1286],
    [Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER],
    [1286.4, null], ['1286', null], [true, null], [-1, null],
    [Number.MAX_SAFE_INTEGER + 1, null],
]) {
    const result = context.parseStatus(JSON.stringify({...base, creditBalance: balance}));
    assert.ok(result, 'Invalid optional balance must not discard quota');
    assert.equal(result.creditBalance, expected);
    assert.equal(result.fiveHour.usedPercent, 18);
}
for (const encoded of ['1e309', '-1e309']) {
    const text = JSON.stringify({...base, creditBalance: null}).replace('"creditBalance":null', '"creditBalance":' + encoded);
    assert.equal(context.parseStatus(text).creditBalance, null);
}
'''
    subprocess.run(["node", "-e", code], input=json.dumps({**result, "plan": "plus"}), cwd=root, text=True, check=True)
    for balance, expected in (("0.99999999999999999", 0), ("1286.999999999999999999", 1286),
                              ("1286.4038225000", 1286)):
        encoded = json.dumps({**payload, "credits": {"balance": None}})
        encoded = encoded.replace('"balance": null', '"balance": ' + balance)
        encoded = encoded.replace('"used_percent": 18', '"used_percent": 18.25')
        with patch("urllib.request.build_opener") as opener:
            reply = BytesIO(encoded.encode())
            reply.headers = Message()
            opener.return_value.open.return_value = reply
            result = module["fetch_usage"]({"accountId": "fixture-account", "accessToken": "fixture"}, "plus")
        assert result["creditBalance"] == expected, (balance, result)
        assert result["fiveHour"]["usedPercent"] == 18.25
        json.dumps(result)
    print("PASS: credit truncation (strings and numeric JSON), invalid/missing balances, optional snapshot validation")


if __name__ == "__main__":
    check()
