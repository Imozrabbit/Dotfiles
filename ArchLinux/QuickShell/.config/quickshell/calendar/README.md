# Calendar

Desktop calendar for **Quickshell and Hyprland on Linux**, with Week, Month and 14-day Agenda views, recurring events, reminders, holidays and CalDAV.

## Requirements

Requires **Linux x86_64**, **Quickshell**, **Hyprland**, **Qt 6**, **Python 3.11+** and compatible native libraries. Install Python first; on Arch, the installer offers other missing packages with approval. Online calendars need pimsync; reminders need `notify-send` and a notification service. The archive is not compatible with every distribution; see [exact requirements and fonts](docs/installation.md#requirements).

## Install

Download the archive and matching `.sha256` together from a trusted [Calendar GitHub release](https://github.com/Imozrabbit/Dotfiles/releases), not Dotfiles' unrelated latest release or a standalone script. Checksums detect changed downloads, not publisher compromise. In their directory, run as your user (not sudo);
use matching filenames for your release and a new private directory outside the target:

```sh
sha256sum -c calendar-v0.1.5-linux-x86_64.tar.gz.sha256 &&
mkdir -m 700 calendar-install &&
tar -xzf calendar-v0.1.5-linux-x86_64.tar.gz -C calendar-install &&
sh calendar-install/calendar/install.sh --archive "$PWD/calendar-v0.1.5-linux-x86_64.tar.gz"
```

Installs empty to `~/.config/quickshell/calendar` without launching Calendar, starting services or editing Hyprland. If existing data or settings block installation, stop and review the warning; **do not delete them**. For installations inside a checkout, see [Git checkouts](docs/installation.md#git-checkouts).

## Update

For release-installed copies, run the installed updater from a terminal in your active desktop session:

```sh
sh "$HOME/.config/quickshell/calendar/update.sh"
```

Open Calendar and check events, sync and reminders ([run commands](#run)). Confirm to remove the previous code:

```sh
sh "$HOME/.config/quickshell/calendar/update.sh" --confirm
```

Or, before confirmation, restore previous code and owned services:

```sh
sh "$HOME/.config/quickshell/calendar/update.sh" --rollback
```

Updates and rollback preserve current calendar data; rollback does not undo server changes. If an update or rollback fails, keep data and recovery files and review the message.

For **0.1** or **0.1.1**, follow [older updater recovery](docs/installation.md#older-updater-recovery). Before updating **0.1.2** or **0.1.3** to **0.1.4 or newer**, install `libarchive.so.13` (`libarchive` on Arch); those updaters do not check for it. See the [installation guide](docs/installation.md#update) for exceptional cases.

## Run

Start Calendar:

```sh
quickshell --path "$HOME/.config/quickshell/calendar"
```

Show or hide its window while it is running:

```sh
quickshell --path "$HOME/.config/quickshell/calendar" ipc call calendar toggle
```

Use toggle instead of starting a second instance; configure startup and shortcuts yourself.

## Usage notes

- Add a calendar using the settings gear. Imported files and subscriptions are read-only; editing or deleting a recurring event affects the whole series.
- Reminders need Calendar running, even with its window hidden; missed deadlines are skipped, not replayed. **Urgent** requests critical notifications for editable events; the notification service controls display and Do Not Disturb. Urgency is device-only, not included in CalDAV or ZIP backups. Loading can defer reminders or fall back to normal urgency with a warning; failed sends are not retried. See [reminder delivery](docs/development.md#reminder-delivery).
- [ZIP backups](docs/export.md) are **unencrypted** and may contain private events, links and CalDAV passwords. Keep them private and import only trusted backups.

## Guides

- [Import a calendar file](docs/maintenance.md#one-time-import-workspace)—successful import moves the selected original.
- [Subscribe to an online calendar link](docs/subscriptions.md).
- [Connect an editable CalDAV calendar](docs/maintenance.md#panel-added-caldav).
- [Conversion, removal and recovery](docs/maintenance.md)—read before changing a connection or deleting data.
- [Appearance overrides](docs/appearance.md#complete-defaults).
- [Development and recurrence rules](docs/development.md).

## Roadmap

### Implemented in 0.1

- [x] Editable local calendars, read-only ICS imports and read-only URL subscriptions.
- [x] Two-way CalDAV sync, server-calendar creation and conflict review.
- [x] Conversion between local and synced calendars; keep-local recovery when a server calendar is unavailable.
- [x] Local deletion, or server-calendar deletion that keeps a reviewed local copy.
- [x] Recurring events and reminders.
- [x] Release-package installation, updates, confirmation and rollback without resetting calendar data.

### Implemented for 0.1.3

- [x] Calendar color presets: select, save custom RGB/ARGB colors and remove saved swatches.

### Implemented for 0.1.4

- [x] Live appearance overrides.
- [x] Portable ZIP export for profiles, original event data and connection settings.
- [x] ZIP import with offline preview, rename/skip for ID collisions and CalDAV conflict review.

### Implemented for 0.1.5

- [x] Per-reminder urgency for editable events.
- [x] Centered reminder warnings.
- [x] ZIP toolbar and file picker refinements.
