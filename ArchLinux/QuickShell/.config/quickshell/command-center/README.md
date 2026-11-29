# Quickshell Command Center

A configurable control panel for **Hyprland**, built with [Quickshell](https://quickshell.org/): notifications, media, volume, microphone, display brightness, power buttons, and optional quick-action tiles.

It includes its own notification service. **SwayNC is not required.**

## Install, update and run

Requires **Hyprland**, a recent **Quickshell** build with notification, Bluetooth, PipeWire, and MPRIS support, and Qt 6 Quick Controls and Quick Layouts.
Install **JetBrainsMono Nerd Font** for icons and **Atkinson Hyperlegible Next** for text. Notification storage uses standard GNU `coreutils` and `findutils`.

Copy the complete `command-center/` folder to `~/.config/quickshell/command-center/` (or `$XDG_CONFIG_HOME/quickshell/command-center/`), preserving executable permissions. When copying the development checkout, omit Git-ignored files and `.gitignore`.

**Before starting, stop any other notification service**, such as SwayNC, Dunst or Mako, and remove its automatic startup entry if you are replacing it. Only one notification service can run in your session. You do not need to uninstall the old service.

Run these commands in a terminal inside your Hyprland session:

```sh
qs -c command-center -d
qs -c command-center ipc call command-center toggle
```

The first command starts the service in the background. The panel starts hidden; the second command opens it. Use `qs -c command-center` without `-d` to see errors in your terminal.

To start on login, add this line to your Hyprland configuration:

```ini
exec-once = qs -c command-center -d
```

<details>
<summary>Install or update directly from GitHub</summary>

Requires `curl`, GNU `tar`, and standard system tools including `realpath` and `awk`. This downloads the repository's **default branch**, which must already contain `command-center/`. For another published branch, replace `/HEAD` at the end of the download URL with `/refs/heads/YOUR_BRANCH`.

Use the same block for first installation and updates. It downloads and checks the new copy before stopping command-center, replacing its folder, and restarting it. A failed download or extraction leaves the old installation running.

**This replaces the entire installed `command-center/` folder, including local edits, with no rollback. Use it only for client copies, never your development checkout.**

A directly symlinked module is refused; a symlinked parent is allowed, including for a Git-ignored ThinkPad client. Entrypoint paths are resolved when matching running instances.

Development markers and tracked files in an enclosing Git checkout are refused when Git is available. The block does not install dependencies, add startup entries, or directly change sibling settings or saved notification data. Other Quickshell configurations are not stopped.

```sh
(
    set -eu
    config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
    install_dir="$config_dir/command-center"
    if [ -L "$install_dir" ] || { [ -e "$install_dir" ] && [ ! -d "$install_dir" ]; } \
        || [ -e "$install_dir/.git" ] \
        || [ -e "$install_dir/.gitignore" ] || [ -d "$install_dir/tests" ]; then
        printf '%s\n' "Refusing to replace a symlink, non-directory, or development copy: $install_dir" >&2
        exit 1
    fi
    if [ -d "$install_dir" ]; then
        resolved_dir=$(realpath -m -- "$install_dir")
        if [ -L "$install_dir/shell.qml" ]; then
            resolved_entry=$(realpath -m -- "$install_dir/shell.qml")
            case "$resolved_entry" in
                "$resolved_dir"/*) ;;
                *) printf '%s\n' "Refusing external entrypoint symlink" >&2; exit 1 ;;
            esac
        fi
        if command -v git >/dev/null 2>&1 \
            && git -C "$install_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            tracked=$(git -C "$install_dir" ls-files -- .)
            if [ -n "$tracked" ]; then
                printf '%s\n' "Refusing to replace tracked files: $install_dir" >&2
                exit 1
            fi
        fi
    fi
    matching_entrypoints() {
        listing=$(qs list --all --no-color) || return 1
        [ "$listing" = "No running instances." ] && return 0
        paths=$(printf '%s\n' "$listing" | awk '
            /^Instance [[:alnum:]]+:$/ { headers++ }
            /^  Config path: \// { paths++; print substr($0, 16) }
            END { if (!headers || headers != paths) exit 1 }
        ') || return 1
        target=$(realpath -m -- "$install_dir/shell.qml") || return 1
        while IFS= read -r entrypoint; do
            resolved=$(realpath -m -- "$entrypoint") || return 1
            [ "$resolved" != "$target" ] || printf '%s\n' "$entrypoint"
        done <<EOF
$paths
EOF
    }
    stage=$(mktemp -d)
    trap 'rm -rf -- "$stage"' EXIT
    curl -fL https://codeload.github.com/Imozrabbit/Dotfiles/tar.gz/HEAD \
        -o "$stage/dotfiles.tar.gz"
    tar -xzf "$stage/dotfiles.tar.gz" -C "$stage" --strip-components=5 \
        --wildcards \
        --exclude='*/command-center/tests' \
        --exclude='*/command-center/dev' \
        --exclude='*/command-center/tmp' \
        --exclude='*/command-center/AGENTS.md' \
        --exclude='*/command-center/.gitignore' \
        '*/ArchLinux/Quick[Ss]hell/.config/quickshell/command-center'
    test -f "$stage/command-center/shell.qml"
    mkdir -p "$config_dir"
    if [ -d "$install_dir" ]; then
        instances=$(matching_entrypoints) || { printf '%s\n' "Could not inspect running instances" >&2; exit 1; }
        if [ -n "$instances" ]; then
            while IFS= read -r entrypoint; do
                qs kill --any-display -p "$entrypoint" || exit 1
            done <<EOF
$instances
EOF
        fi
        remaining=$(matching_entrypoints) || { printf '%s\n' "Could not recheck running instances" >&2; exit 1; }
        if [ -n "$remaining" ]; then
            printf '%s\n' "Command Center instances still running; refusing to replace" >&2
            exit 1
        fi
    fi
    rm -rf -- "$install_dir"
    mv -T -- "$stage/command-center" "$install_dir"
    qs -c command-center -d
)
```

The service starts with the panel hidden; use the toggle command above to open
it. The archive pattern accepts both `QuickShell` and `Quickshell` directory names.

</details>

Keep sibling `command-center-local.json` and saved notification data in place.
When moving to another computer, copy only the module and settings you want to reuse, not notification history or thumbnails.

### Optional tools

Install or configure only what you need. Missing tools or devices leave the
corresponding controls unavailable.

| Feature                     | Requirements                                                                                                                                                                        |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Volume and microphone       | PipeWire and a session manager, such as WirePlumber.                                                                                                                                |
| Media controls              | A player that exposes MPRIS desktop media controls.                                                                                                                                 |
| Audio visualizer            | `cava` built with the PipeWire input backend.                                                                                                                                       |
| Built-in display brightness | `brightnessctl` and permission to change the backlight.                                                                                                                             |
| External display brightness | `ddcutil`, access to the monitor's I²C device, and DDC/CI enabled in the monitor's own menu.                                                                                        |
| Network and VPN tiles       | NetworkManager (`nmcli`); the network toggle also needs the Rofi confirmation setup below.                                                                                          |
| Bluetooth tile              | BlueZ, a Bluetooth adapter, and `busctl` from systemd.                                                                                                                              |
| Power confirmations         | `rofi`, XWayland for the bundled `-x11` prompts, and a readable `~/.config/rofi/themes/confirmation-box.rasi`. With `XDG_CONFIG_HOME`, the theme goes under that directory instead. |
| Shutdown and reboot         | `hyprshutdown` and a Hyprland version supporting the Lua dispatcher used by the bundled commands. See Power buttons below.                                                          |
| Lock, suspend, hibernate    | systemd; locking needs an existing screen-locker integration, and hibernation needs a working system hibernation setup.                                                             |
| Stay-awake tile             | An existing `idle-inhibit.service` user unit. See Optional setup below.                                                                                                             |
| LocalSend tile              | A separately configured firewall helper and narrowly scoped non-interactive `sudo` permission. Installing LocalSend alone is not enough.                                            |
| Night-light tile            | `hyprsunset` already running, with working `hyprctl hyprsunset` commands. See [Hyprsunset setup](#hyprsunset-screen-warmth).                                                        |

The Rofi theme, idle-inhibit unit, and LocalSend helper are **not bundled**.
The separate `Confirm_rofi` launcher scripts are not required by command-center; keep them if the application launcher still uses them.

## Configuration

Create `~/.config/quickshell/command-center-local.json` beside the `command-center/` folder, not inside it. With `XDG_CONFIG_HOME`, use `$XDG_CONFIG_HOME/quickshell/command-center-local.json`.

**Only include settings you want to change.** Missing settings use defaults.

Saving valid JSON applies changes immediately, without restarting. Invalid fields fall back to defaults or are ignored; broken JSON keeps the last working configuration. Save `{}` to restore defaults.

JSON needs double quotes, no comments, and no trailing commas. Lists replace the whole corresponding default list: keep every entry you still want, in the order you want it. An empty list (`[]`) hides that list's contents.

**Quick actions are empty by default.** Add tiles using the example below.

### Full example

These are the built-in defaults, including every configurable palette color.

You do not need to copy the whole example.

<details>
<summary>Complete command-center-local.json example</summary>

```json
{
  "panel": { "width": 300, "height": 900 },
  "toast": { "width": 350, "height": 0 },
  "background": { "color": "#0f1416", "opacity": 0.4 },
  "padding": { "left": 16, "right": 16 },
  "colors": {
    "panelBorder": "#00000000",
    "section": "#40171c1f",
    "sectionAlt": "#40171c1f",
    "mediaSurface": "#661b2023",
    "mediaSpectrum": "#88d0ec",
    "mediaLyricsBackground": "#38000000",
    "contextMenuBackground": "#1b2023",
    "notificationSurface": "#661b2023",
    "toastBackground": "#8c161616",
    "toastButtonBackground": "#80343b40",
    "sectionBorder": "#00000000",
    "text": "#dee3e6",
    "muted": "#bfc8cc",
    "tile": "#661b2023",
    "tileHover": "#992f3437",
    "gridTile": "#661b2023",
    "gridTileHover": "#992f3437",
    "sliderTrack": "#661b2023",
    "tileActive": "#88d0ec",
    "onActive": "#003544",
    "tileBorder": "#00000000",
    "activeBorder": "#00000000",
    "hoverBorder": "#00000000",
    "bevel": "#00000000",
    "danger": "#ffb4ab",
    "warning": "#c3c3eb",
    "powerLock": "#88d0ec",
    "powerLogout": "#ffb786",
    "powerSuspend": "#f2d58a",
    "powerHibernate": "#a8c7fa"
  },
  "media": {
    "cavaEnabled": true,
    "playPauseCooldown_ms": 200,
    "turntable_secondsPerRotation": 3.955,
    "turntable_baseTintStrength": 0.10,
    "floatingMinimumWidth": null,
    "floatingBackgroundOpacity": null,
    "floating_backgroundBrightnessLimit": 0.25,
    "floating_volumeTintStrength": 0.2,
    "floating_cavaTintStrength": 0.2,
    "sourceNames": {},
    "fontSizes": { "title": 14, "artist": 13, "lyrics": 14, "highlightedLyrics": 16 },
    "titleFont": { "family": "Atkinson Hyperlegible Next", "weight": "bold" },
    "artistFont": { "family": "Atkinson Hyperlegible Next", "weight": "normal" },
    "lyricsFont": { "family": "Atkinson Hyperlegible Next", "weight": "bold" },
    "highlightedLyricsFont": { "family": "Atkinson Hyperlegible Next", "weight": "bold" },
    "highlightedLyricsTintStrength": 0.15,
    "lyricsLineSpacing": 4,
    "lyricsFollowDelay_ms": 5000,
    "lockscreen": {
      "monitor": null,
      "lyricsAnchor": "center",
      "lyricsPadding": { "top": 1, "right": 1, "bottom": 1, "left": 1 },
      "lyricsOffset": { "x": 0, "y": 0 },
      "lyricsAlignment": "right",
      "lyricsViewportHeightPercent": 70,
      "lyricsGaps": { "outer": 30, "inner": 41 },
      "lyricsFont": { "family": "BigBlueTermPlus Nerd Font Mono", "weight": "normal", "size": 22 },
      "highlightedLyricsFont": { "family": "BigBlueTermPlus Nerd Font Mono", "weight": "normal", "size": 24 },
      "outerLyricsFont": { "family": null, "weight": null, "size": null },
      "metadataAnchor": "center",
      "metadataPadding": { "top": 1, "right": 1, "bottom": 1, "left": 1 },
      "metadataOffset": { "x": 0, "y": 0 },
      "metadataAlignment": "center",
      "metadataWidth": 350,
      "metadataOrder": [["artist"], ["title", "icon"]],
      "metadataSpacing": { "items": 6, "rows": 3 },
      "artistFont": { "family": "BigBlueTermPlus Nerd Font Mono", "weight": "normal", "size": 14 },
      "titleFont": { "family": "BigBlueTermPlus Nerd Font Mono", "weight": "normal", "size": 17 },
      "playbackIconSize": 17
    }
  },
  "quickActions": [],
  "powerActions": [
    { "id": "hibernate", "enabled": true, "tooltip": "Hibernate", "command": "./power/actions/confirm.sh hibernate" },
    { "id": "suspend", "enabled": true, "tooltip": "Suspend", "command": "./power/actions/confirm.sh suspend" },
    { "id": "logout", "enabled": true, "tooltip": "Log out", "command": "./power/actions/confirm.sh logout" },
    { "id": "lock", "enabled": true, "tooltip": "Lock session", "command": "/usr/bin/loginctl lock-session" },
    { "id": "reboot", "enabled": true, "tooltip": "Reboot", "command": "./power/actions/confirm.sh reboot" },
    { "id": "poweroff", "enabled": true, "tooltip": "Power off", "command": "./power/actions/confirm.sh poweroff" }
  ],
  "sliders": [
    { "type": "volume", "length": 2, "enabled": true },
    { "type": "microphone", "length": 1, "enabled": true },
    { "type": "brightness", "length": 2, "enabled": true }
  ],
  "sections": [
    { "id": "quickActions", "enabled": true, "spacingBefore": 12 },
    { "id": "media", "enabled": true, "spacingBefore": 6 },
    { "id": "sliders", "enabled": true, "spacingBefore": 12 },
    { "id": "notifications", "enabled": true, "spacingBefore": 8, "headerSpacing": 8 }
  ]
}
```

</details>

### Display and layout

| Option | What it does |
| --- | --- |
| `panel.width` / `panel.height` | Panel size in pixels. Positive whole numbers; defaults: 300 × 900. The panel fits within the screen. |
| `toast.width` | Notification popup width in pixels. Positive whole number; default: 350. Limited to the available screen width. |
| `toast.height` | Height of each popup. Default `0` fits its content; a positive whole number requests a fixed height, limited to the screen. |
| `background.color` | Panel background in `#RRGGBB` format. Default: `#0f1416`. |
| `background.opacity` | Background opacity from 0 (transparent) to 1 (solid). Default: 0.4. |
| `padding.left` / `padding.right` | Horizontal content padding in pixels. Non-negative numbers; their sum must not exceed 64. Default: 16 each. |
| `sections` | Ordered list of `quickActions`, `media`, `sliders`, and `notifications`. Each entry has `id`, `enabled` (default `true`), and non-negative whole-number `spacingBefore` in pixels. |
| `sliders` | Ordered list of `volume`, `microphone`, and `brightness`. Each entry has `type`, `enabled` (default `true`), and `length`: 1 for half-width or 2 for full-width. |

Power buttons stay above the ordered sections. Setting `enabled` to `false` hides a control; it does not turn off its device or service. Hiding the notifications section does not stop notification popups.

The `notifications` section also accepts `headerSpacing`: the gap below its heading (or error label, when present) and before the history viewport.
Use a non-negative whole number of logical pixels representable as a safe integer; default and invalid-value fallback: 8. At `0`, history retains its fixed 6-pixel top inset above the card. This is independent of `spacingBefore` and applies live.

### Colors

Override individual colors under `colors`; omitted entries keep the defaults shown in the full example. Use `#RRGGBB` or `#AARRGGBB`, with **alpha first**.

For example, `#801F1F1F` is about 50% opaque. Use `#00000000` for transparent. This differs from `background.color`, which uses separate `background.opacity`.

| Color keys | Surface or role |
| --- | --- |
| `panelBorder`, `sectionBorder` | Panel and section borders. |
| `section`, `sectionAlt` | Section backgrounds. |
| `mediaSurface` | Command-center card color; floating card fallback RGB and default background alpha. |
| `mediaSpectrum` | Audio visualizer. |
| `mediaLyricsBackground` | Lyrics footer shade over the media card. |
| `contextMenuBackground` | Context menus, including monitor selection. |
| `notificationSurface` | Notification history cards. |
| `toastBackground`, `toastButtonBackground` | Notification popups and their buttons. |
| `text`, `muted` | Main and secondary text. |
| `tile`, `tileHover` | General buttons and their hover color. |
| `gridTile`, `gridTileHover` | Quick-action tiles and their hover color. |
| `sliderTrack` | Unfilled slider track. |
| `tileActive`, `onActive` | Active accent and text/icons on that accent. |
| `tileBorder`, `activeBorder`, `hoverBorder`, `bevel` | Button edges and decorative highlights. |
| `danger`, `warning` | Warning and destructive-action accents. |
| `powerLock`, `powerLogout`, `powerSuspend`, `powerHibernate` | Individual power-button accents. |

### Quick actions

Add a `quickActions` list to your local file. This example shows the available controls; the four requiring extra host setup start hidden. Change their `enabled` values only after setting them up.

```json
{
  "quickActions": [
    { "id": "dnd", "icon": "󰂛", "tooltip": "Do not disturb" },
    { "id": "network", "icon": "󰖩", "tooltip": "Networking" },
    { "id": "bluetooth", "icon": "󰂯", "tooltip": "Bluetooth" },
    { "id": "vpn", "icon": "󰖂", "title": "VPN", "display": "details", "defaultProfile": "My VPN", "profileNames": { "My VPN": "Home" }, "enabled": false },
    { "id": "idle-inhibit", "icon": "󰅶", "title": "Stay awake", "enabled": false },
    { "id": "localsend", "icon": "󰒍", "tooltip": "LocalSend LAN access", "scriptPath": "~/.config/nftables/scripts/localsend-mode.py", "enabled": false },
    { "id": "hyprsunset", "icon": "󰖔", "tooltip": "Night light", "temperature": 4500, "enabled": false }
  ]
}
```

Merge this list into an existing file rather than adding a second `quickActions` key. Remove entries you do not want. Built-in tiles show the actual service state, not a separately configured on/off value.

| ID | What it controls |
| --- | --- |
| `dnd` | Do Not Disturb for this notification service. |
| `network` | All NetworkManager networking, not just Wi-Fi. Asks for confirmation; turning it off can disconnect SSH and downloads. |
| `bluetooth` | Bluetooth adapter power, not individual pairing or device connections. |
| `vpn` | Saved NetworkManager VPN/WireGuard profiles. Connects `defaultProfile` when none are active; turning it off disconnects **all** active VPN/WireGuard profiles. |
| `idle-inhibit` | Starts/stops the `idle-inhibit.service` user unit. |
| `localsend` | The external helper's LocalSend LAN allowance, not the entire firewall or the LocalSend application. |
| `hyprsunset` | Applies the configured color temperature or restores the identity filter. Does not start or stop Hyprsunset. |

<details>
<summary>Quick-action options</summary>

| Option | What it does |
| --- | --- |
| `id` | One of the built-in IDs above. Other IDs are display-only previews, not custom command launchers. |
| `icon` | Required non-empty icon or short text. |
| `enabled` | Show the tile. Default: `true`. |
| `tooltip` | Hover text; also used as the title when `title` is missing. Default: empty. |
| `tooltipOn` / `tooltipOff` | Optional hover text for the current on/off state. |
| `display` | `icon` or `details`. Detailed tiles occupy two columns and show a title and status. Default: `icon`, except `idle-inhibit`, which defaults to `details`. |
| `title` | Text on a detailed tile. Defaults to `tooltip`. |
| `type` | `normal` (default) or `toggle` for display-only previews. Built-in tiles always follow their service state. |
| `active` / `details` | Initial on/off state and sample status text for previews. Default: `false` / empty. Ignored for built-in tiles. |
| VPN `defaultProfile` | Exact saved NetworkManager profile name. Default: `CH-Zurich`; replace this with your own. The module does not create VPN profiles. |
| VPN `profileNames` | Display-name replacements, for example `{ "My VPN": "Home" }`. Default: `{}`. Does not rename the real profile. |
| LocalSend `scriptPath` | Absolute path or `~/` path to the external helper. Default: `~/.config/nftables/scripts/localsend-mode.py`. |
| Hyprsunset `temperature` | Whole-number color temperature from 1000 to 20000 K. Default: 4500. |

Put VPN, LocalSend, and Hyprsunset options inside their corresponding tile.
If you repeat a built-in ID, its first enabled entry supplies the service options.

</details>

### Power buttons

`powerActions` controls the order and visibility of `hibernate`, `suspend`, `logout`, `lock`, `reboot`, and `poweroff`. Each entry accepts `id`, `enabled`, `tooltip`, and `command`. Omit `command` to keep that action's bundled default.

All bundled actions except lock ask for confirmation. Only an exact **Yes** runs the action. The Rofi theme and anything it imports must exist before those prompts can work.

Shutdown/reboot use Hyprland's Lua dispatcher and `hyprshutdown`; use your own confirmed commands if your Hyprland version differs.

Logout uses `hyprshutdown` when available, otherwise `hyprctl dispatch exit`.

**Lock requires an existing screen locker that handles `loginctl lock-session`.** That command does not install or launch a locker by itself. Check your lock setup before relying on this button.

Custom commands run through `/bin/sh` from the `command-center/` folder. Use trusted commands and preserve confirmations for destructive actions. You can point to your existing confirmation scripts; they are not removed or replaced.

### Media and brightness

- Swipe between sources or use **Ctrl+Left/Right** while media has focus. MPD/RMPC appears first; available playback controls depend on the player. Stremio Shuffle and Repeat are disabled.
- **To desktop** creates a draggable, source-pinned copy on the focused screen. Resize from its bottom-right corner; hover near the bottom to adjust volume where supported. Stremio has no volume bar.
- Floating MPD **Lyrics** cycles through **Off**, **One line**, and **Multi-line**, and is enabled when matching timed text loads. Place `.lrc` files under `~/Music/lyrics/Apple Music` with paths matching their tracks under `~/Music/Apple Music`. In multi-line mode, scrolling pauses following until the configured delay expires; clicking a seekable lyric seeks and resumes following.
- Right-click the brightness slider, or use the Menu key or **Shift+F10**, to select a display. Built-in backlights use `brightnessctl`; external displays use `ddcutil`.

The optional lock-screen overlay displays `mpd-mpris` metadata and timed lyrics without accepting input; Hyprlock handles authentication. Set `media.lockscreen.monitor` to an exact, case-sensitive output name (for example, `"DP-2"`) to opt in. It requires Hyprland with `above_lock` support, Hypridle 0.1.8+ owning `org.freedesktop.ScreenSaver` on the session bus, and Python 3 PyGObject (Arch: `python-gobject`). Add a layer rule for namespace `quickshell-command-center-lock-media` with `above_lock = 1`. You may also need to adjust your `quickshell-command-center-media-copy` rule to keep floating lyrics off while locked. Metadata remains when lyrics are unavailable; lyrics hide after 20 seconds paused or on stop.

Configure these keys under `media`; see [Full example](#full-example) for defaults. Changes apply live; invalid values fall back to defaults.

| Keys | Values and behavior |
| --- | --- |
| `cavaEnabled` | Boolean. CAVA is optional; media controls work without it. Its generated config is `$XDG_CONFIG_HOME/cava/quickshell/<shell-id>/config`, separate from standalone `cava/config`. |
| `playPauseCooldown_ms`, `turntable_secondsPerRotation` | Integer 0–1000 ms; number 0.1–60 seconds, respectively. Zero cooldown does not remove the player state-update wait. |
| `turntable_baseTintStrength`, `floating_backgroundBrightnessLimit`, `floating_volumeTintStrength`, `floating_cavaTintStrength`, `highlightedLyricsTintStrength` | Numbers 0–1. Highlight tint affects the active lyric when artwork is available. |
| `floatingMinimumWidth`, `floatingBackgroundOpacity` | Minimum width: safe whole logical px ≥ 92, or `null` for panel-based sizing; capped to the screen. Opacity: 0–1, or `null` to inherit `colors.mediaSurface` alpha. |
| `sourceNames` | Desktop-entry ID to panel label map; floating cards have no source label. |
| `fontSizes`, `titleFont`, `artistFont`, `lyricsFont`, `highlightedLyricsFont` | Sizes are whole logical px 1–32; fonts have `family` and `weight`. Highlighted settings style one-line lyrics and the active multi-line cue; other cues use lyric settings. |
| `lyricsLineSpacing`, `lyricsFollowDelay_ms` | Non-negative safe integer logical px; integer 0–2147483647 ms, respectively. A zero delay resumes following when scrolling stops. |

Lock-screen keys below are under `media.lockscreen`. Lyrics and metadata have separate placement and styles; both default to center and can overlap.

| Keys | Values and behavior |
| --- | --- |
| `monitor` | Output name or `null` to disable. A disconnected output stays disabled until connected. |
| `lyricsAnchor`, `metadataAnchor` | `top left`, `top` (`top center`), `top right`, `left` (`center left`), `center`, `right` (`center right`), `bottom left`, `bottom` (`bottom center`), or `bottom right`. Case and whitespace are normalized; centered axes use the padded area's center. |
| `lyricsPadding`, `metadataPadding` | Independent `top`, `right`, `bottom`, `left` finite values ≥ 1 logical px. If padding leaves less than 1 px on an axis, both edges on that axis revert to 1 px. |
| `lyricsOffset`, `metadataOffset` | Signed finite `x`, `y` logical px after anchoring; positive moves right or down. Unclamped offsets can move content off-screen. |
| `lyricsAlignment`, `metadataAlignment` | `left`, `right`, or `center` (`centered` alias). Lyrics align text within the viewport; metadata aligns each row within its box. |
| `lyricsViewportHeightPercent` | Number > 0 and ≤ 100, relative to **half** the screen height: `70` means 35% of screen height. Width is at most half the screen or 540 logical px; dimensions fit the padded area. |
| `lyricsGaps`, `metadataSpacing` | Finite logical px 0–`Number.MAX_SAFE_INTEGER`, including fractions. Lyrics use `outer` and `inner` gaps between entries; metadata uses `items` and `rows` gaps. |
| `lyricsFont`, `highlightedLyricsFont`, `outerLyricsFont` | Separate lock-screen fonts with `family`, `weight`, `size`. The five lyric slots use outer, regular, highlighted, regular, outer styles. Omitted, null, or invalid outer fields inherit independently from `lyricsFont`, with inherited size 3 px smaller (minimum 1). |
| `metadataWidth`, `metadataOrder` | Width is finite logical px ≥ 1, capped to padded width. Order is rows of `artist`, `title`, and `icon`, each at most once; omitted items are hidden and `[]` hides metadata only. |
| `artistFont`, `titleFont`, `playbackIconSize` | Metadata fonts have `family`, `weight`, `size`; icon size is whole logical px 1–32. |

Font sizes are whole logical px 1–32; weights accept names from `thin` through `black` or integers 1–1000. Install font families before use and restart Quickshell after installing a font.

## Controls and notifications

Open or hide the panel from a shortcut or a bar button:

```sh
qs -c command-center ipc call command-center toggle
```

Optional Hyprland binding:

```ini
bind = SUPER, N, exec, qs -c command-center ipc call command-center toggle
```

To hide it without accidentally reopening it:

```sh
qs -c command-center ipc call command-center close
```

The panel opens on the focused monitor and stays there until closed. It takes keyboard focus when the pointer enters. Clicking elsewhere or leaving the panel does not automatically hide it; use the toggle or close command. `close` returns `false` if already hidden, which is not an error.

Notification popups appear at the top-right of the monitor focused when they arrive. Hovering or focusing a popup pauses its timeout.

The panel groups saved notifications by application; use its clear buttons to remove one, a group,
or all history. Actions and inline replies depend on support from the sending application and are only available while the notification is still live.

**Do Not Disturb (DND)** hides ordinary popups while still allowing critical notifications. Ordinary notifications can still enter history; transient ones are not saved. Turning DND off does not replay suppressed popups. DND survives a configuration reload, starts off after a process restart, and is not reset by hiding its tile.

You can also control DND without adding a tile:

```sh
qs -c command-center ipc call notifications toggleDnd
qs -c command-center ipc call notifications setDnd true
qs -c command-center ipc call notifications setDnd false
```

### Bar integration

The `notifications` target retains read-only `dnd` and `hasHistory`, and typed `dndStateChanged(bool)` and `historyStateChanged(bool)` signals. `hasHistory` means panel-history presence, not unread status: visible popups and transient notifications do not count, and opening the panel does not reset it. Saved history may appear after restoration.

For synchronized state, start a listener in one terminal:

```sh
qs -c command-center ipc listen notifications notificationStateSnapshot
```

In another terminal, request a snapshot. Retry with a fresh ID each time until this listener receives an echo of one of its outstanding IDs:

```sh
id='BarA.Confirm_1:x'
qs -c command-center ipc call notifications requestNotificationState "$id"
```

IDs must match `[A-Za-z0-9][A-Za-z0-9._:-]{0,127}` (ASCII). Invalid IDs return `false` and emit nothing. Valid IDs return `true` and synchronously emit even without a listener; `true` does not confirm subscription.

On Quickshell 0.3.2 revision `9b0f339`, listener stdout contains one raw JSON object per LF-delimited line, with boolean `dnd` and `hasHistory` and string-or-null `requestId`. Changes use null; requests echo their ID:

```jsonl
{"dnd":false,"hasHistory":true,"requestId":null}
{"dnd":false,"hasHistory":true,"requestId":"BarA.Confirm_1:x"}
```

After the matching echo, apply it and all subsequent snapshots in stream order, including other clients' echoes; no separate property read is needed. Signals are shared and not replayed. On EOF or connection failure, including exit 0, start a new listener and repeat the handshake. In an offscreen native fixture on that build, a listener survived a successful soft QML reload; process restart exited 0, and a new listener observed reset DND and restored history. No public count/content API or SwayNC-compatible command is provided.

### Saved data

Notification data stays on each computer:

- History: `~/.local/state/quickshell/notification-history.json`.
- Thumbnail copies: `~/.local/state/quickshell/notification-thumbnails/`.

These paths use `$HOME/.local/state`, even if `XDG_STATE_HOME` points elsewhere.
History can contain private messages. Do not publish it or copy another
computer's history into this installation. Module updates should leave it alone.

Previews are independent copies: deleting the original image after capture does
not remove its thumbnail. Failed-capture warnings clear when their notification
is removed or replaced. Storage and cleanup errors remain until the failed
operation recovers.

## Optional setup

### Stay awake

The tile needs a systemd user unit named `idle-inhibit.service`. If you already have one, keep your existing setup. Otherwise, create a drop-in user systemd unit `~/.config/systemd/user/idle-inhibit.service` with:

```ini
[Unit]
Description=Manual idle inhibitor

[Service]
Type=simple
ExecStart=/usr/bin/systemd-inhibit --what=idle --who=idle-inhibit --why=manual-idle-inhibition --mode=block /usr/bin/sleep infinity
```

Then run:

```sh
systemctl --user daemon-reload
```

Do not enable it at login unless you want inhibition permanently active. The tile starts and stops it on demand. Your idle manager must respect systemd idle inhibitors; this does not prevent manual locking or manual suspend.

### LocalSend

Leave LocalSend's tile disabled unless you already have a suitable firewall helper. It must accept `status`, `on`, and `off`; successful `status` prints exactly `on` or `off`.

The tile calls it through `sudo -n`, which cannot prompt for a password. Use a root-controlled helper with narrowly scoped sudo permission, never unrestricted passwordless sudo. Firewall rules and peer policies remain your own setup.

### Hyprsunset (screen warmth)

**Installing Hyprsunset does not start it.** The tile controls an already-running Hyprsunset process; it does not launch one. Run the following commands inside your active Hyprland graphical session, not an unrelated SSH session.

First, check the exact status command used by the tile. It only reads the state:

```sh
hyprctl hyprsunset identity get
```

Expected output is `true` (warming off) or `false` (warming on). Either means the service is reachable. An error or any other output leaves the tile unavailable.

If the command cannot connect, check whether Hyprsunset is running:

```sh
pgrep -a -x hyprsunset
```

#### Start now and enable automatic startup with systemd

The Arch Linux package includes a **user service** named `hyprsunset.service`.

If you choose this startup method, do not also run Hyprsunset manually or through a Hyprland startup entry. Stop any manually started copy before switching.

From a terminal inside Hyprland `systemctl --user edit hyprsunset.service` in order to set a base line:
```sh
[Service]
ExecStart=
ExecStart=/usr/bin/hyprsunset --temperature 4500 --identity
```

Then:
```sh
systemctl --user enable --now hyprsunset.service
systemctl --user status hyprsunset.service --no-pager
hyprctl hyprsunset identity get
```

The bundled unit requires `graphical-session.target` and a `WAYLAND_DISPLAY` value in the systemd user manager. Hyprsunset's IPC also uses `HYPRLAND_INSTANCE_SIGNATURE`. If logs indicate missing session environment, import only those variables from a terminal inside the active Hyprland session,
then restart the service:

```sh
systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
systemctl --user restart hyprsunset.service
hyprctl hyprsunset identity get
```

If your Hyprland session does not manage `graphical-session.target`, use the Hyprland startup method below instead. If the unit is not found, your installed package may not provide it.

#### Alternative: start directly from Hyprland

Use this instead of the systemd service. If no Hyprsunset process is running, start it in a terminal and leave that terminal open:

```sh
hyprsunset --identity
```

This starts without applying a warming filter. In another terminal, retry the status command. If startup fails, read its terminal error; installing the package alone does not guarantee a compatible Hyprland/Hyprsunset setup.

For this startup method, add the command to your existing Hyprland startup configuration to run at login. With a Lua configuration, add it to your `hyprland.start` handler, for example:

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("hyprsunset --identity")
end)
```

For an older INI-style configuration, use this instead:

```ini
exec-once = hyprsunset --identity
```

Use only one startup method. If a user service or another startup entry already runs Hyprsunset, keep that setup rather than starting a second copy. Startup changes apply at the next Hyprland login; the manual command above handles the current session.

#### Enable the tile with either startup method

In `command-center-local.json`, set your existing `hyprsunset` quick action's `enabled` to `true`. Its `temperature` is a whole number from 1000 to 20000 K (default: 4500). Reopen the panel to refresh its status.

If Hyprsunset is already running but `identity get` still fails or is unsupported, check its logs and use compatible, up-to-date Hyprland and Hyprsunset versions.

Do not start extra copies to work around an IPC failure. Existing schedules in `~/.config/hypr/hyprsunset.conf` can change the filter later; the tile does not replace those profiles or other tools controlling the filter.

[Official Hyprsunset configuration and usage](https://wiki.hypr.land/hypr-ecosystem/user/hyprsunset/).

### Compositor effects

Window names for your own Hyprland layer rules:

- Panel: `quickshell-command-center`.
- Notification popups: `quickshell-command-center-toast`.
- Desktop media copy: `quickshell-command-center-media-copy`.

Blur and Hyprglass are optional compositor effects, not requirements.

Background colors and opacity can be configured without them.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| Nothing appears after starting | The panel starts hidden. Run the toggle command. |
| Startup/import error | Run `qs -c command-center` in a terminal and check the required Quickshell/Qt modules. |
| Notifications appear in another application | Stop the other notification service and its automatic startup, then restart command-center. |
| No quick-action tiles | The default list is empty. Add the tiles you want to `quickActions`. |
| Power/network prompt does not open | Check Rofi, XWayland, the confirmation theme, and any files imported by that theme. |
| A device control is unavailable | Check the corresponding tool, service, device permissions, and setup in Optional tools. |
| Screen warmth is unavailable | Run `hyprctl hyprsunset identity get` inside Hyprland; it must return `true` or `false`. See [Hyprsunset setup](#hyprsunset-screen-warmth). |
| VPN will not connect | Use the exact saved profile name in `defaultProfile`; it must identify one profile unambiguously. |
| Colors or settings do not change | Check that the JSON file is beside the module, not inside it, and contains valid JSON. |
| Notification history reports an error | Check the path and permissions. History must be a regular owner-only file (0600), and its thumbnail directory must be private (0700). Invalid data is preserved rather than silently overwritten. |
| Inline reply fails after an application replaces a notification | Some Quickshell builds have an upstream reply-replacement issue. Affected builds may need an upstream update. |
