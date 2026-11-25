# Optional setup and troubleshooting

[Back to README](../README.md)

## WLMouse battery

Supports Beast X wired and 1K receiver devices (`36a7:a884` / `36a7:a882`).
Install the bundled device-specific permission rule:

```sh
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
sudo install -m 0644 "$config_dir/bar/scripts/70-wlmouse.rules" /etc/udev/rules.d/70-wlmouse.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --action=add --subsystem-match=hidraw
sudo udevadm settle
python3 "$config_dir/bar/scripts/wlmouse.py"
```

Reconnect the mouse/receiver if needed. The final command should print JSON
without sudo. Then enable `modules.mouseBattery`. Hover refresh has a ten-second
cooldown; left-click refreshes immediately. Failed readings show `N/A`.

## DJI Mic Mini

On the client with the USB receiver (`2ca3:4011`), install dependencies and the rule:

```sh
sudo pacman -S python-pyusb libusb
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
sudo install -m 0644 "$config_dir/bar/scripts/70-dji-mic-mini.rules" /etc/udev/rules.d/70-dji-mic-mini.rules
sudo udevadm control --reload-rules
```

Reconnect the receiver from an active local desktop session, then verify without sudo:

```sh
python3 "$config_dir/bar/scripts/dji-mic-battery.py"
```

Enable `"djiMicBattery": true` inside `modules` in `bar-local.json` on that PC.
Global and per-output switches are supported; defaults and this machine's live
override keep it disabled. Disabled outputs create no collector; all enabled
outputs share one service. Reads run every minute, with hover refresh throttled
to once per ten seconds. Left-click refreshes immediately, bypassing that cooldown.
Queries never overlap, including repeated clicks; the 20-second watchdog sends
SIGTERM and waits for process exit/stream completion, allowing USB cleanup.

Only transmitter batteries are shown. Level **1 is full**; **2–7 indicate
descending charge**. These are charge tiers, not exact percentages. Tooltip shows
raw levels; missing devices, permissions, dependencies or readings show `N/A`.

The collector may temporarily detach the receiver's kernel driver. Do not run
parallel copies or use it during firmware updates. Test on the target client
before relying on it while recording.

## Quota

OpenAI uses local ChatGPT workspace credentials; OpenCode Go uses a usage-only API
key file. Enable `modules.quota`. Neither a Codex installation nor an OpenCode
login is needed for OpenAI. Left-click the quota box to refresh the providers
shown on that output.

```json
"quota": {
  "providers": ["openai", "go"],
  "openai": { "plan": ["plus"], "display": ["5h", "week"] },
  "go": { "display": ["5h", "week", "month"] }
}
```

`providers` controls left-to-right chip order. Each provider's `display` selects
which tiers appear on the chip and their order. Hover details still list all
available quota windows. OpenAI supports `5h` and `week`; Go also supports `month`.
Set `openai.plan` globally in `bar-local.json` to an ordered list: `["plus"]`
(default) or `["business"]` selects a fixed plan. Use `["plus", "business"]`
or the reverse to enable right-click switching on the OpenAI chip. Switching
follows the configured order, is shared across outputs, and never rewrites
`bar-local.json`. The first valid plan is selected at startup. Live reload keeps
a manually selected plan if it remains in the list; otherwise it selects the
first. Restart selects the first again. Unknown and duplicate entries are
dropped; an empty or invalid list falls back to `["plus"]`. Legacy strings
`"plus"` and `"business"` still select fixed plans. Provider and display
settings can vary per output. The tooltip identifies the selected plan even
when usage is unavailable.
Providers are separated by a slim divider; tiers within one provider use the
existing dot separator. Omitted or invalid values fall back to the defaults.
Refresh runs every five minutes and on click; failures stay independent per
provider.

### OpenAI credentials

Create the Git-ignored `bar/api/openai.json` as an owner-only file in an
owner-writable-only directory:

```sh
install -d -m 700 ~/.config/quickshell/bar/api
touch ~/.config/quickshell/bar/api/openai.json
chmod 600 ~/.config/quickshell/bar/api/openai.json
```

Edit it privately, replacing placeholders for the plans you use:

```json
{
  "plus": {
    "accountId": "PLUS_ACCOUNT_ID",
    "accessToken": "PLUS_ACCESS_TOKEN",
    "sessionCookies": { "__Secure-next-auth.session-token": "PLUS_SESSION_COOKIE" }
  },
  "business": {
    "accountId": "BUSINESS_ACCOUNT_ID",
    "accessToken": "BUSINESS_ACCESS_TOKEN",
    "sessionCookies": { "__Secure-next-auth.session-token": "BUSINESS_SESSION_COOKIE" }
  }
}
```

In Firefox developer tools, use Storage → Cookies for `chatgpt.com` to find the
session cookie. Include exactly `__Secure-next-auth.session-token` or all its
numbered chunks starting at `.0`; optional `_account` is the only other allowed
cookie. Use the `accessToken` from `/api/auth/session`, or the Bearer token from
the WHAM usage request's Raw Headers, and the matching workspace account ID from
that request's `ChatGPT-Account-Id` header. Match each entry to its workspace.
`sessionCookies` is optional: manually supplied `accessToken` works without it,
but must be replaced manually when expired or rejected.

Session cookies are sensitive browser session credentials. Keep them out of Git,
logs, client copies and backups. They can expire, rotate or be rejected; replace
them manually if rejected. With cookies, a missing or expired token, or an HTTP
401 from usage, triggers a request to `https://chatgpt.com/api/auth/session` using
only those cookies. The collector verifies the workspace identity and atomically
updates the selected entry's token and any rotated cookie chunks. Usage requests
go only to `https://chatgpt.com/backend-api/wham/usage` with the access token and
workspace ID. No inference is called. This unofficial interface may change.

From `bar/`, try `python3 scripts/openai_usage.py plus` (or `business`); this
command can renew credentials.

### OpenCode Go key

Place the Go key at `bar/api/go-usage.key`, owner-only:

```sh
install -d -m 700 ~/.config/quickshell/bar/api
touch ~/.config/quickshell/bar/api/go-usage.key
chmod 600 ~/.config/quickshell/bar/api/go-usage.key
# Write the usage-only token into that file with your editor.
```

The key file is Git-ignored and excluded from client updates. Do not put it in
`bar-local.json`, source, logs, or a shared archive. Rotate the key if it leaks.
The collector reads it directly; it never appears in process arguments or output.

Chips show **percentage remaining**, not used: `󰔛 75%`, `󰨳 60%`, `󰃭 20%`, or
ordered combinations. Missing tiers show `N/A`. The tooltip shows reset times and
status. OpenAI also shows **Credits** directly above **Banked resets**; fractional
credit digits are discarded (`1364.14` becomes `1364`). This is a credit count,
not euros. Go has no credits or banked-reset fields. Five circles summarize OpenAI
banked resets: `● ● ● ● ● +2` means seven. The bar never redeems resets or fetches
individual expirations.

The Go collector only calls `https://opencode.ai/inference/go/v1/usage`, not
inference. Neither collector prints tokens or account details.

## Battery charge limits

Charge-limit controls require supported sysfs threshold files and narrowly
scoped permission for the existing `sudo -n` writes. Do not grant unrestricted
sudo access to enable them. Ordinary battery display needs no sudo setup.

## Personal files

These are local data, not files to distribute with `bar/`:

| File | Purpose |
| --- | --- |
| `$XDG_CONFIG_HOME/quickshell/bar-local.json` (default `~/.config/quickshell/bar-local.json`) | Per-machine settings. |
| `bar/api/openai.json` | Private OpenAI workspace credentials; never publish or copy to clients. |
| `bar/api/go-usage.key` | Private OpenCode Go usage key; never publish or copy to clients. |
| `~/.local/state/quickshell/weather.json` | Saved weather locations/cache. |
| `~/.cache/quickshell/wifi_status.json` | Wi-Fi status cache. |

Do not copy or commit runtime/authentication data.

## Troubleshooting

- **No bar:** check the output name with `hyprctl monitors`, its `mode`, and startup command.
- **Runtime errors:** stop only the existing bar, then run `qs -c bar` in a terminal.
  Do not launch a duplicate or stop a running lockscreen.
- **No network/Wi-Fi:** check module switches, NetworkManager and default route;
  inspect `nmcli` and `resolvectl status`.
- **Missing sensors:** CPU temperature needs `k10temp`/`coretemp`, GPU metrics need
  `amdgpu`, and battery/AC data comes from `/sys/class/power_supply`.
- **Peripheral `N/A`:** check connection, permissions and the setup above. A sleeping
  mouse is not necessarily disconnected.
- **Quota `N/A`:** check the reported error/last update and selected plan. Update
  expired or rejected OpenAI credentials in `bar/api/openai.json`.
- **Proton blocked:** close gaming processes and read the reason; never bypass safety checks.
- **Narrow-screen overlap:** hide modules or reduce per-output spacing; layout order is fixed.
