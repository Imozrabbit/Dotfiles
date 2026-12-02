# Alt-tab view

A Hyprland window picker built with Quickshell.

## Install and run

Requires a Hyprland session, Quickshell 0.3.2 with Hyprland, Wayland and screencopy support, Qt Quick 6.9 or newer, and Qt5Compat.GraphicalEffects (`qt6-5compat` on Arch). Atkinson Hyperlegible Next is optional.

<details>
<summary>Download or update directly from GitHub</summary>

Requires `curl`, GNU `tar`, Git and standard GNU core utilities. This replaces only the `alt-tab_view` config; local edits in an existing install are lost. Development or Git-tracked copies are refused.

Before updating a running install, stop only this config:

```sh
qs kill -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/alt-tab_view"
```

Run the following to install or update:

```sh
(
    set -eu
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES

    parent="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
    case "$parent" in
        /*) ;;
        *) echo "Error: config directory must be an absolute path." >&2; exit 1 ;;
    esac
    command -v git >/dev/null || { echo "Error: git is required." >&2; exit 1; }
    mkdir -p -- "$parent"
    parent=$(cd -P -- "$parent" && pwd -P)
    install_dir="$parent/alt-tab_view"

    if [ -L "$install_dir" ]; then
        echo "Error: destination is a symlink: $install_dir" >&2
        exit 1
    fi
    if [ -e "$install_dir" ]; then
        if [ ! -d "$install_dir" ] || [ -e "$install_dir/.git" ] || [ -L "$install_dir/.git" ]; then
            echo "Error: destination is not an install directory or is a Git checkout." >&2
            exit 1
        fi
        if [ ! -f "$install_dir/shell.qml" ] || [ -L "$install_dir/shell.qml" ]; then
            echo "Error: destination has no regular shell.qml install marker; refusing to replace it." >&2
            exit 1
        fi
    fi

    probe="$parent"
    while :; do
        if [ -e "$probe/.git" ] || [ -L "$probe/.git" ]; then
            tracked=$(GIT_DISCOVERY_ACROSS_FILESYSTEM=1 git -C "$parent" ls-files -- alt-tab_view) || {
                echo "Error: cannot inspect Git metadata; refusing to replace destination." >&2
                exit 1
            }
            if [ -n "$tracked" ]; then
                echo "Error: destination has Git-tracked files; refusing to replace it." >&2
                exit 1
            fi
            break
        fi
        [ "$probe" = / ] && break
        probe=${probe%/*}
        [ -n "$probe" ] || probe=/
    done

    work=$(mktemp -d "$parent/.alt-tab-view-install.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$work"' EXIT
    curl -fL --retry 3 -o "$work/source.tar.gz" \
        https://codeload.github.com/Imozrabbit/Dotfiles/tar.gz/refs/heads/master
    tar -xzf "$work/source.tar.gz" -C "$work" --strip-components=5 \
        --exclude='tests' --exclude='tmp' --exclude='.gitignore' \
        --exclude='.qmlls.ini' --exclude='__pycache__' \
        --exclude='*.pyc' --exclude='*.pyo' --exclude='*.qmlc' --exclude='*.jsc' \
        Dotfiles-master/ArchLinux/QuickShell/.config/quickshell/alt-tab_view

    for file in shell.qml layouts/qmldir layouts/SmartGridLayout.qml \
        modules/qmldir modules/Hyprview.qml modules/SearchBox.qml \
        modules/WindowThumbnail.qml modules/WindowPreviewPlaceholder.qml \
        modules/WorkspaceMiniMap.js; do
        if [ ! -f "$work/alt-tab_view/$file" ]; then
            echo "Error: source is incomplete (missing $file); existing install was not replaced. Try again when the source is complete." >&2
            exit 1
        fi
    done

    rm -rf -- "$install_dir"
    mv -T -- "$work/alt-tab_view" "$install_dir"
)
```

</details>

Inside a Hyprland session, start the config in the background, then toggle the picker:

```sh
qs -c alt-tab_view -d -n
qs ipc -c alt-tab_view call expose toggle
```

After an update, start it again with `qs -c alt-tab_view -n -d`. IPC methods `open` and `close` can replace `toggle` in the command above.

## Configuration

Edit `shell.qml`:

- `liveCapture: false` refreshes still captures every 125 ms while the picker is open. Set it to `true` for live capture.
- `moveCursorToActiveWindow: false` leaves the cursor in place when activating a window. Set it to `true` to move the cursor.

## How to use

Type to filter windows. Use arrow keys or Tab / Shift+Tab to select, then Enter to activate. Left-click activates a window; middle-click closes the clicked window. Escape or a click on empty space dismisses the picker.
