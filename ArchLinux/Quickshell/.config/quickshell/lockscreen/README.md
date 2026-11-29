# Lockscreen

Quickshell session lock using `WlSessionLock`, separate password and fingerprint PAM contexts, per-output wallpaper state, and IPC target `lock`. `shell.qml` composes service; service owns lock/auth/suspend state; view renders the clock, greeting, authentication status, and input. Hyprland starts it once; `hypridle` requests lock lifecycle through IPC.

Requires Quickshell with PAM/session-lock support, Hyprland, `hypridle`, `fprintd`, PAM, `jq`, GNU coreutils `timeout`, `JetBrainsMono Nerd Font Mono`, `BigBlueTermPlus Nerd Font Mono`, `Departure Mono`, `Atkinson Hyperlegible Next`, and `Great Vibes`.

## File map

- `shell.qml` — `ShellRoot` entrypoint; instantiates `Service`.
- `Service.qml` — session-lock lifecycle, PAM, fingerprint cycles, suspend handling, IPC, stranded-lock recovery.
- `LockView.qml` — lock/preview UI, clock and time-based greeting, password input, balanced wallpaper effect, fingerprint retry.
- `Theme.qml` — fixed colors, font, dimensions, fallback wallpaper.
- `WallpaperState.qml` — watches wallpaper state; resolves output path and image mode.
- `pam/quickshell-lock-password` — password-only `pam_unix.so` stack.
- `pam/quickshell-lock-fingerprint` — fingerprint-only `pam_fprintd.so max-tries=3 timeout=15` stack.

## Security invariants

- Both PAM contexts wait for compositor confirmation. Unlock only on explicit `PamResult.Success`; all other PAM results stay locked.
- Password and fingerprint use separate PAM stacks. Do not add `system-auth` or `pam_faillock`.
- Password input clears on submission, and the buffered response clears before being sent to PAM. Both clear on completion, abort, unlock, or lock reset.
- At most three real fingerprint cycles per lock. Observed aborts and PAM start or runtime errors do not consume a cycle.
- If the locker exits while the session is secure, the compositor can remain locked. See [Stranded-lock recovery](#stranded-lock-recovery). Do not stop the production locker while locked.

## Runtime and Hyprland

- Autostart: `qs -n -p ~/.config/quickshell/lockscreen` in `config/autostart.lua`.
- `hypridle.conf`: 300 s runs `loginctl lock-session`; 360 s calls `prepareSuspend` before turning DPMS off. The DPMS resume hook enables DPMS and calls `resumeAfterSuspend`. At 600 s, Hypridle runs `systemctl suspend` only if IPC `status` reports `.secure == true`.
- `inhibit_sleep = 3` makes Hypridle wait for compositor lock notification using a logind delay inhibitor, subject to logind's inhibitor timeout.
- Sleep hooks: before sleep, Hypridle calls `prepareSuspend`, waits 250 ms, then calls `loginctl lock-session`. The wait is not a lock confirmation check. After sleep, Hypridle enables DPMS and calls `resumeAfterSuspend`.
- `prepareSuspend` pauses authentication: password input is disabled and submissions are ignored while paused. `resumeAfterSuspend` restores otherwise eligible input.
- `lock_cmd` calls IPC `lock`; fallback starts `QUICKSHELL_LOCK_ON_START=1 qs -n -d -p /home/Zrabbit/.config/quickshell/lockscreen`.
- Keep `cursor.no_hardware_cursors = true` in `config/input.lua`; hardware cursors become invisible after resume.

## Wallpaper state

Path: `~/.local/state/quickshell/wallpapers.json`

```json
{"outputs":{"HDMI-A-1":{"wallpaper":"/path/image.png","mode":"fill"}}}
```

Output key is Wayland screen name. Modes: `stretch` → stretch; `fill`/`crop` → aspect crop; `center` → pad; `tile` → tile; missing/other → aspect fit.

Missing or malformed state, or an output without a valid path, uses the `Theme.qml` wallpaper. If the configured image fails to load, the view tries the theme wallpaper once; if that fails or was already the source, it shows a solid background. Only the wallpaper effect paints the image. A state reload refreshes images on all outputs, including unchanged paths.

## Setup and operation

```sh
root=/home/Zrabbit/.config/quickshell/lockscreen
sudo install -o root -g root -m 0644 "$root/pam/quickshell-lock-password" /etc/pam.d/quickshell-lock-password
sudo install -o root -g root -m 0644 "$root/pam/quickshell-lock-fingerprint" /etc/pam.d/quickshell-lock-fingerprint
qs -n -d -p "$root"                                   # start service
qs -p "$root" ipc call lock preview                    # preview; click to close
qs -p "$root" ipc call lock lock                       # request lock
qs -p "$root" ipc call lock status                      # JSON state
qs -p "$root" log -t 200 --no-color                    # service events
```

Re-run both `install` commands after PAM template changes.

### Lock IPC and preview

IPC `lock lock` returning `ok` acknowledges a new lock request or an already requested or active lock. An accepted request stays `.pending` while password PAM is being checked or no named screen has positive width and height. Once both are ready, the service requests the compositor lock without polling or a fixed startup delay. If the password PAM file is confirmed missing or unreadable, the service rejects any unsent request and subsequent calls return `missing-pam` until the file is ready.

`isLocked()` can return `"true"` and `status.locked` can be `true` before the compositor confirms the lock. Callers that require confirmation must check `status.secure == true`.

Preview loads its view only while visible and does not grab the keyboard. Click it or call `lock hidePreview` to dismiss it. Accepting a lock request closes preview immediately; `lock preview` returns `locked` while a lock is pending or active. The preview and lock views share one clock updated on the minute and disabled when no views are visible.

### Authentication

`status.passwordPamState` and `status.fingerprintPamState` each report `checking`, `ready`, or `unavailable`. `ready` means the PAM file was read, not that authentication will succeed. Observed file loss aborts and clears the affected attempt without releasing a lock already in progress or secure.

During password verification, the field stays focused and read-only while input is otherwise eligible. Enter neither submits nor retries fingerprint until verification finishes. Lock views still share input across outputs, and suspend still disables input. PAM errors show `Password authentication unavailable` instead of `Authentication failed (N)`.

When fingerprint PAM is ready, the service runs one bounded `fprintd-list` probe per lock. It repeats the probe only if fingerprint PAM becomes ready again after file loss. Only a successful exit with an enrollment record (thumbs count) marks fingerprint available. Preview may show cached availability but never launches a probe. One scan starts automatically once the probe confirms enrollment and the compositor confirms the lock is secure.

After about 15 seconds without a finger (`timeout=15`), or on a generic fingerprint PAM error (including a failed start), scanning stops without an automatic retry. The locker cannot distinguish a timeout from some sensor errors. The fingerprint icon keeps its normal idle color, and the center prompt returns to `Enter your password` unless password verification is in progress. A neutral `Fingerprint scan paused — tap icon to retry` notice appears for up to two seconds unless an authentication error takes precedence. Retry, cancellation, or reset clears the notice. Click the fingerprint icon or press Enter with an empty password field to retry.

A fingerprint session that ends in a mismatch shows `Fingerprint failed — tap icon to retry (N remaining)`. After three failed sessions in one lock, it shows `Fingerprint disabled — enter password`. PAM allows up to three tries per session (`max-tries=3`); timeouts and generic errors do not count toward the per-lock limit.

A scan interrupted by suspend can restart after a one-second delay on resume. A completed timeout stays idle after wake.

## Stranded-lock recovery

Automatic takeover requires Hyprland `misc:allow_session_lock_restore = true` and only one deployed locker. `hyprctl locked` cannot distinguish an orphaned lock from one with a live owner. Use `qs -n` as shown above to avoid a duplicate of this config. `QUICKSHELL_LOCK_ON_START=1` waits for password PAM even if its file is missing at startup and does not bypass compositor policy.

When password PAM and a usable screen are ready and no lock is requested or active, the service queries `hyprctl locked` once under GNU `timeout`. It accepts only `true` or `false` on successful exit. IPC `status.recovery` reports:

| State | Meaning |
|---|---|
| `waiting` | Startup check has not started. |
| `checking` | Query is in progress. |
| `recovering` | Query reported a lock; waiting for compositor confirmation. |
| `resolved` | Query confirmed no lock, or the compositor reported `.secure` (required to confirm takeover). |
| `unresolved` | Query failed, prerequisites changed, or the compositor rejected or ended the takeover. |
| `unconfirmed` | No secure confirmation within six seconds. The service logs a warning without cancelling the in-progress Wayland lock. |

## Verification

```sh
/usr/lib/qt6/bin/qmllint -I /usr/lib/qt6/qml /home/Zrabbit/.config/quickshell/lockscreen/{Theme,WallpaperState,LockView,Service,shell}.qml
```

Import checks, extracted-logic fixtures, and offscreen QtTest are not live smoke tests. Check password and fingerprint unlock, output changes, DPMS wake, suspend, and preview interaction separately. Test takeover only in an approved disposable session with a recovery route, not by stopping the production locker.

Hyprland and Hypridle checks (the last command suspends the system):

```sh
luac -p /home/Zrabbit/.config/hypr/config/autostart.lua
luac -p /home/Zrabbit/.config/hypr/config/input.lua
hyprctl configerrors
timeout 1s hypridle -v -c /home/Zrabbit/.config/hypr/hypridle.conf
(sleep 5; systemctl suspend) & loginctl lock-session
```

Running `hypridle -c` while normal `hypridle` runs can report duplicate `ScreenSaver` service; this is second-instance behavior, not necessarily parse failure.

## Troubleshooting

| Symptom | Check / recovery |
|---|---|
| `missing-pam` | Install the password PAM file root:root `0644`; check `passwordPamState` with `qs -p ~/.config/quickshell/lockscreen ipc call lock status`. |
| Fingerprint unavailable | Check `fingerprintPamState`, `journalctl -b -u fprintd.service`, and `fprintd-list "$USER"`. |
| Suspend fingerprint race | Use `qs -p ~/.config/quickshell/lockscreen log -t 200 --no-color`; expect `fingerprint-paused`, `fingerprint-resume-requested`, `fingerprint-resumed`. |
| Cursor invisible after resume | Keep Hyprland `no_hardware_cursors = true`; reload Hyprland. |
| Wrong/solid wallpaper | Inspect state JSON, output name, configured path, and `Theme.qml` `fallbackWallpaper`. |
| Stranded compositor lock | Restart the configured locker with `qs -n` as shown in [Setup and operation](#setup-and-operation). Check `status.recovery` and logs; see [Stranded-lock recovery](#stranded-lock-recovery) for prerequisites. |
