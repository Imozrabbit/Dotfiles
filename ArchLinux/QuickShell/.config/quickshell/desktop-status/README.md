# Desktop Status

Transparent desktop widgets built with [Quickshell](https://quickshell.org/).
They sit behind application windows and run independently of the bar.

## Features

- **OpenAI/Codex:** remaining weekly and 5-hour quota, with reset countdowns and credit balance.
- **WLMouse Beast X:** battery percentage and charging status (wired or 1K receiver).
- **DJI Mic Mini:** battery tiers and charging status for each transmitter.

Click a reading to refresh. Batteries refresh every minute; quota every five minutes and at reset. `+` means charging; `N/A` means no reading is available.
Mic levels run from `FULL` to `L7` (lowest), not exact percentages.
Credits appear beside the OPENAI heading, truncated to whole credits; zero or unavailable balances are hidden.

## Requirements

- Linux with a Wayland compositor supporting layer-shell, such as Hyprland.
- Quickshell, Qt 6 Quick and Python 3.
- **BigBlueTermPlus Nerd Font** and **ttyclock** fonts.
- For DJI readings: PyUSB and libusb.
- For quota readings: private ChatGPT workspace credentials for each enabled plan.

Quota shows subscription allowance, not API billing. It does not use the OpenCode database or login and does not require Codex to be installed. The unofficial ChatGPT endpoints may change.

## Setup

Place this folder at `~/.config/quickshell/desktop-status`, then run:

```sh
qs -c desktop-status
```

To start with Hyprland, add to your Hyprland config:

```ini
exec-once = qs -c desktop-status -d
```

To stop:

```sh
qs -c desktop-status kill
```

### OpenAI quota credentials

Store credentials in `api/openai.json` under this config. The path is Git-ignored.
If it is a symlink, open and edit its actual target privately without replacing the symlink. The target must be a regular file owned by your user with mode `600` and one hard link; both the `api` directory and the target's parent directory must be owned by your user and writable only by their owner.

Use placeholders like these for the plans you enable:

```json
{
  "plus": {
    "accountId": "PLUS_ACCOUNT_ID",
    "accessToken": "PLUS_ACCESS_TOKEN"
  },
  "business": {
    "accountId": "BUSINESS_ACCOUNT_ID",
    "accessToken": "BUSINESS_ACCESS_TOKEN",
    "sessionCookies": {
      "__Secure-next-auth.session-token": "SESSION_COOKIE_VALUE",
      "_account": "OPTIONAL_ACCOUNT_COOKIE_VALUE"
    }
  }
}
```

For each workspace, use Firefox DevTools **Network** to inspect a successful authenticated ChatGPT workspace request containing `Authorization: Bearer ...` and `ChatGPT-Account-Id`. Copy only the token after `Bearer` into `accessToken` and the account ID into `accountId`. For optional renewal cookies, use **Storage → Cookies → chatgpt.com**. Include either `__Secure-next-auth.session-token` or its complete numbered set starting at `__Secure-next-auth.session-token.0`, plus `_account` only if present. An empty `accessToken` requires session cookies. Transfer secrets only to a private editor, never commands, chat, screenshots or logs.

Missing credentials show `N/A`. If a token is missing, expired or rejected with HTTP 401, the collector can attempt renewal using the cookies and save verified rotations. Renewal can rotate the browser session; live renewal has not been verified.

### USB permissions

If battery readings are unavailable, run these from the `desktop-status/` folder:

```sh
sudo install -m 0644 scripts/70-*.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
```

Reconnect the mouse/receiver afterward. Existing rules installed for the bar also work; normal readings do not need sudo.

**Disable `mouseBattery` and `djiMicBattery` in the bar if running both configs.**
Do not run competing battery collectors. Stop this config before updating DJI firmware, using the stop command above rather than force-killing its Python worker.

## Configuration

Edit `Config.qml` to change the monitor, position, size, fonts and colors.
The default monitor is `HDMI-A-1`; change it to your display name.

`quotaPlans` defaults to `["plus", "business"]`; set the ordered list to one plan to restrict it. Invalid and duplicate entries are dropped; if none remain, the defaults are used. The first plan is selected at startup. Right-click the OpenAI section to cycle when more than one plan is enabled; left-click still refreshes. Live reload keeps the selection if it remains allowed, while restart resets it. Selection is shared across outputs; headings show `OPENAI - Plus` or `OPENAI - Business`.

Set `quotaEnabled`, `mouseBatteryEnabled` or `micBatteryEnabled` to `false` to hide a module and stop its polling. Changes reload automatically.
