# Quickshell Wallpaper Switcher

A wallpaper picker for **Hyprland**, built with [Quickshell](https://quickshell.org/). Choose images for individual monitors and preview them before applying.

## Install and run

Requires **Hyprland**, **Quickshell** with Hyprland and Wayland support, Qt 6 Quick Controls, Quick Layouts and FolderListModel (Qt Declarative), and **JetBrainsMono Nerd Font** for icons. Applying wallpapers also needs Bash, `realpath`, and Python 3.9 or newer.

For desktop wallpapers, install `swaybg` or use an already-running compatible `hyprpaper`. For lock-screen backgrounds, you need an existing Hyprlock setup. The picker shows all utilities whether or not they are installed.

Copy `wallpaper_switcher/` to `~/.config/quickshell/wallpaper_switcher/` (or `$XDG_CONFIG_HOME/quickshell/wallpaper_switcher/`), preserving its folder structure and executable permission on `scripts/apply.sh`. For all manual client copies, including GitHub downloads, omit `tests/`, `tmp/`, `.gitignore`, `.qmlls.ini`, and caches.

Before updating, wait for any **Confirm** operation to finish, then close only the wallpaper switcher. Do not stop other Quickshell configurations. Replace the whole installed folder; keep your images outside it.

Run in a terminal inside your Hyprland session:

```sh
qs -c wallpaper_switcher
```

The picker opens on demand and exits when closed. Opening it does not restore your desktop wallpaper.

<details>
<summary>Download or update directly from GitHub</summary>

Requires `curl`, GNU `tar`, and standard system tools. This downloads the `master` branch. Use it only for client copies, never your development checkout. **A full replacement removes edits inside the installed folder**; saved desktop choices and your Hyprlock configuration are separate.

The command checks the new copy before replacing the old one. If the final move fails during an update, it prints the path to the retained old copy.

```sh
(
    set -eu
    config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
    install_dir="$config_dir/wallpaper_switcher"
    if [ -L "$install_dir" ] || { [ -e "$install_dir" ] && [ ! -d "$install_dir" ]; } \
        || [ -e "$install_dir/.git" ] || [ -e "$install_dir/.gitignore" ] \
        || [ -d "$install_dir/tests" ]; then
        echo "Refusing symlink, non-directory, or development copy: $install_dir" >&2
        exit 1
    fi
    if [ -d "$install_dir" ] && command -v git >/dev/null 2>&1 \
        && git -C "$install_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
        && [ -n "$(git -C "$install_dir" ls-files -- .)" ]; then
        echo "Refusing to replace tracked files: $install_dir" >&2
        exit 1
    fi
    mkdir -p "$config_dir"
    stage=$(mktemp -d "$config_dir/.wallpaper-switcher-update.XXXXXXXX")
    trap 'if [ -e "$stage/old" ]; then echo "Old copy retained at $stage/old" >&2; else rm -rf -- "$stage"; fi' EXIT
    curl -fL https://codeload.github.com/Imozrabbit/Dotfiles/tar.gz/refs/heads/master \
        -o "$stage/dotfiles.tar.gz"
    tar -xzf "$stage/dotfiles.tar.gz" -C "$stage" --strip-components=5 \
        --exclude='*/wallpaper_switcher/tests' --exclude='*/wallpaper_switcher/tmp' \
        --exclude='*/wallpaper_switcher/.gitignore' --exclude='*/wallpaper_switcher/.qmlls.ini' \
        --exclude='*/__pycache__' --exclude='*.py[cod]' --exclude='*.qmlc' --exclude='*.jsc' \
        Dotfiles-master/ArchLinux/QuickShell/.config/quickshell/wallpaper_switcher
    test -f "$stage/wallpaper_switcher/shell.qml"
    test -f "$stage/wallpaper_switcher/core/WallpaperFiles.js"
    test -f "$stage/wallpaper_switcher/scripts/apply.sh"
    test -x "$stage/wallpaper_switcher/scripts/apply.sh"
    test -f "$stage/wallpaper_switcher/scripts/apply.py"
    test -f "$stage/wallpaper_switcher/scripts/hyprlock.py"
    if [ -d "$install_dir" ]; then
        mv -T -- "$install_dir" "$stage/old"
    fi
    mv -T -- "$stage/wallpaper_switcher" "$install_dir"
    trap - EXIT
    rm -rf -- "$stage"
)
```

Then open the picker using the command above.

</details>

## Configuration

Open **Explorer** or press **Tab** to open Finder, then navigate to a folder and click the bookmark icon on the left of the Finder header to use it on the next launch. The icon is filled when the current folder is bookmarked; click it again there to clear the bookmark. Bookmarking another folder replaces it. A marker appears to the right of the saved folder when it is listed. Changing the bookmark does not change the folder currently being browsed.

Without a bookmark, or if the saved folder is unavailable, the picker starts in the system Pictures folder (typically `~/Pictures`), creating it with `mkdir` if needed. An unavailable bookmark is retained. If Pictures creation fails, the picker stays in Home and shows an error above **Confirm**.

The bookmark and desktop selections are saved per machine in `~/.local/state/quickshell/wallpapers.json` (or `$XDG_STATE_HOME/quickshell/wallpapers.json`), separately from the installed folder, so an update keeps them. To restore desktop selections at login without opening the picker, add this to your Hyprland configuration:

```ini
exec-once = ~/.config/quickshell/wallpaper_switcher/scripts/apply.sh
```

Adjust the path if you use a custom `XDG_CONFIG_HOME`. Hyprpaper must already be running when its wallpapers are restored. Point any existing restore hook at the updated script: older scripts cannot read new saves.

## How to use

1. Open **Explorer** or press **Tab**, then navigate through folders to your images. Optionally search by filename.
2. Select an image, **Select Monitor**, **Select Utility**, and **Select Fit Mode**. Use **Preview** to check the result.
3. Click **Confirm** to apply.

For Hyprlock, the fit mode is automatically **Cover**. The picker changes only the selected monitor's background in `~/.config/hypr/hyprlock.conf` (or `$XDG_CONFIG_HOME/hypr/hyprlock.conf`), adding a block if needed; it does not configure the locker or change saved desktop choices. Existing background blocks must name individual monitors. Configurations using `source` includes or shared background blocks are refused.

## Troubleshooting

- **Picker fails to open:** Run it from a Hyprland terminal and check the reported Quickshell and Qt dependencies.
- **No images:** Navigate with Explorer to a folder containing images, then optionally bookmark it as described above.
- **Wallpaper does not apply:** Check the message above **Confirm**, the selected utility, and its dependencies. Hyprpaper must already be running.
- **Hyprlock background does not change:** Check the message above **Confirm** and ensure existing background blocks name individual monitors and the configuration does not use `source` includes or shared blocks.
- **Wallpaper is missing after login:** Check the restore script path and make sure Hyprpaper starts before restoration if you use it.
