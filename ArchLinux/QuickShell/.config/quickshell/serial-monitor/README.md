# Serial Monitor

A Quickshell serial monitor for connecting to devices, sending and receiving text, plotting measurements, and saving incoming data. Multiple port tabs let you monitor devices independently.

## Requirements and installation

This release targets x86-64 Arch Linux in a graphical session. It needs Quickshell and Qt 6.12 or an ABI-compatible newer Qt 6 release. Install the packages and verify them:

```sh
sudo pacman -Syu --needed quickshell qt6-serialport
pacman -Q quickshell qt6-base qt6-serialport
```

The dependencies include Qt Quick/QML, SVG and Wayland support. For the intended fonts, optionally install `noto-fonts` and `ttf-jetbrains-mono-nerd`.

<details>
<summary>Install or update directly from GitHub</summary>

Install the built client from the latest default branch. Requires curl, GNU tar, current GNU coreutils (`mv --exchange`), and Qt 6 `qmlformat`. No compilation is required.

Before updating, stop recording and close Serial Monitor. The entire client folder is replaced, including local edits, without a backup. Logs are unaffected.

```sh
bash <<'BASH'
set -eu

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
install_dir="$config_dir/serial-monitor"
action=--update=none-fail

if [ -L "$install_dir" ]; then
    echo "Refusing to replace a symlink: $install_dir" >&2
    exit 1
fi
if [ -e "$install_dir" ]; then
    if [ ! -d "$install_dir" ]; then
        echo "Not a directory: $install_dir" >&2
        exit 1
    fi
    for entry in .git .gitignore native tests CMakeLists.txt; do
        if [ -e "$install_dir/$entry" ] || [ -L "$install_dir/$entry" ]; then
            echo "Refusing to replace a development copy: $install_dir" >&2
            exit 1
        fi
    done
    if [ -n "$(find "$install_dir" -type l -print -quit)" ]; then
        echo "Refusing to replace a folder containing symlinks: $install_dir" >&2
        exit 1
    fi
    unwritable=$(find "$install_dir" -type d ! -writable -print -quit)
    if [ -n "$unwritable" ]; then
        echo "Directory is not writable: $unwritable" >&2
        exit 1
    fi
    if command -v git >/dev/null 2>&1 &&
       git -C "$install_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        tracked=$(git -C "$install_dir" ls-files -- .)
        if [ -n "$tracked" ]; then
            echo "Refusing to replace Git tracked files: $install_dir" >&2
            exit 1
        fi
    fi
    action=--exchange
fi

target=$install_dir
parent=$config_dir
while [ ! -d "$parent" ]; do
    target=$parent
    parent=$(dirname -- "$parent")
done
stage=$(mktemp -d "$parent/.serial-monitor.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
trap 'exit 1' HUP INT TERM

# Stage missing parent folders with the client for a single rename.
client="$stage/new${install_dir#"$target"}"
mkdir -p "$client"
curl -q -fsSL 'https://codeload.github.com/Imozrabbit/Dotfiles/tar.gz/HEAD' -o "$stage/dotfiles.tar.gz"
src='*/ArchLinux/Quick[Ss]hell/.config/quickshell/serial-monitor'
tar -xzf "$stage/dotfiles.tar.gz" -C "$client" --strip-components=6 \
    --wildcards --no-wildcards-match-slash --no-recursion \
    "$src"/{shell.qml,SerialMonitorWindow.qml,SerialMonitorPane.qml,SerialConsole.qml,SerialPlotter.qml,PlotScale.qml} \
    "$src"/ui/{ActionButton.qml,Field.qml,Glyph.qml,Hint.qml,LogAction.qml,Picker.qml,Theme.qml,qmldir,signal.svg} \
    "$src"/build/qml/SerialMonitor/{qmldir,libserialmonitor.so}
invalid=$(find "$client" ! -type d \( ! -type f -o -empty \) -print -quit)
if [ -n "$invalid" ] ||
   ! grep -Fxq 'module ui' "$client/ui/qmldir" ||
   ! grep -Fxq 'module SerialMonitor' "$client/build/qml/SerialMonitor/qmldir" ||
   ! grep -Fxq 'optional plugin serialmonitor' "$client/build/qml/SerialMonitor/qmldir" ||
   ! LC_ALL=C grep -aFq 'qml_register_types_SerialMonitor' "$client/build/qml/SerialMonitor/libserialmonitor.so"; then
    echo "Invalid client files in archive." >&2
    exit 1
fi
for file in "$client"/*.qml "$client"/ui/*.qml; do
    /usr/lib/qt6/bin/qmlformat --ignore-settings "$file" >/dev/null
done

if [ -f "$install_dir/shell.qml" ] && [ -d "${XDG_RUNTIME_DIR:-}/quickshell" ]; then
    listing=$(qs list -p "$install_dir/shell.qml" --any-display --no-color)
    case "$listing" in
        'No running instances for '*) ;;
        *) echo "Close Serial Monitor before updating." >&2; exit 1 ;;
    esac
fi
trap '' HUP INT TERM PIPE
mv -T --no-copy "$action" -- "$stage/new" "$target"
BASH
```
</details>

For manual installation, as your normal user, place the client files in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/serial-monitor/`, with `shell.qml` directly inside it; omit `.gitignore`. Keep the included `build/qml/SerialMonitor/qmldir` and `libserialmonitor.so`; no compilation is required.

Launch as your normal user:

```sh
quickshell -c serial-monitor
```

## First connection

Connect your device with a USB data cable. It needs a serial port and your user needs read/write access. For example, substitute your actual device path:

```sh
ls -l /dev/ttyACM0
```

On Arch, serial devices commonly belong to `uucp`. If access is missing and the device group is `uucp`, add your user and log out and back in:

```sh
sudo usermod -aG uucp "$USER"
```

In the application, refresh the port list, select your port and match the device's baud rate. The default is 9600; custom rates are supported. Connections use 8 data bits, no parity and one stop bit (8N1). Select **Connect**: incoming data appears in **Monitor** when the device sends it.

## Monitor

- **Send:** Type a message, select a line ending and press **Send** or Enter. Text is sent as UTF-8. **None** adds nothing; other choices are **LF**, **CR** and **CRLF**.
- **View:** Use the case-insensitive filter, timestamps and auto-scroll controls. Pause freezes the display, not incoming collection; Clear removes monitor history.
- **Connect more devices:** Use **+** for another port tab. Automatic reconnection requires a reliable device identity; otherwise reconnect manually.

## Plotter

**Plotter** reads the same incoming stream. Send one measurement row per LF or CRLF, with finite numbers separated by spaces, tabs or commas. Named values use `name:value`; their order can change:

```text
12.5, 8
temperature:22.5 humidity:48
humidity:49 temperature:22.7
```

For example, disconnect the port before uploading this sketch to an Arduino, then connect at 9600 baud. The plot shows two opposing sawtooth traces:

```cpp
void setup() {
  Serial.begin(9600);
}

void loop() {
  static int value = 0;
  Serial.print("up:");
  Serial.print(value);
  Serial.print(" down:");
  Serial.println(100 - value);
  value = (value + 1) % 101;
  delay(100);
}
```

- **Format:** An empty field between commas or tabs, or a malformed measurement, skips the whole row and creates a gap. X counts sample positions, not elapsed time.
- **Inspect:** Hover for exact values; `—` means a value is missing. Toggle signals by color.
- **Scale:** **Auto Y** fits visible signals. Turn it off to show Min and Max, then enter bounds with Min < Max.
- **Pause or clear:** Pause freezes the plot display. Clear resets plot history and frees signal slots.

Each port supports 32 signals, 500 retained samples per signal and a live window of up to 500 sample indices. Rows are limited to 4096 bytes excluding the terminator; labels to 64 UTF-8 bytes.

## Logging

- **Save a snapshot:** Choose **TXT** for UTF-8 text or **BIN** for exact raw bytes, then select **Save log**. It saves only retained input, ignoring the display filter and timestamps. TXT retains up to 2,048 lines or 65,536 UTF-16 code units, whichever comes first; BIN retains up to 64 KiB.
- **Capture longer:** Choose a format and select **Record**, then **Stop recording**. Recording collects incoming data independently of display pause, filter, timestamps and Clear.
- **Find logs:** Look in `$XDG_STATE_HOME/qt-serialMonitor/`, or `~/.local/state/qt-serialMonitor/` by default.

## Troubleshooting

| Problem | Check |
| --- | --- |
| No ports | Check the data cable and device, then refresh; the port may be `/dev/ttyUSB0` rather than `/dev/ttyACM0`. |
| Access denied or port busy | Check device permissions and group; close other programs using the port. |
| Garbled output | Match the device baud rate and 8N1 settings. |
| Empty plot | Check for newline-terminated numeric rows and valid separators; try the sketch above. |
| Plugin or Qt version error | Keep the entire folder, including `qmldir` and `libserialmonitor.so`, and use Qt 6.12 or an ABI-compatible newer Qt 6. |
