# ZIP backup and restore

ZIP export and import are available in **0.1.4** or later.

## Back up calendars to ZIP

Open **Export** in **Manage calendars**. **Import** sits immediately to its right.
Open the **ZIP destination** field, browse to a local folder, and enter a filename
or select an existing ZIP. **Use path** checks the destination without writing
and displays it in the field.
Then select **Export ZIP** or explicitly confirm with **Replace ZIP** if the file
exists. If the file changes after you choose it, select it again. If another
application changes it during replacement, Calendar restores the displaced file
or reports its retained path.

**The ZIP is unencrypted. Anyone who can read it can read the events, private
subscription URLs and CalDAV passwords.** Choose a private Linux filesystem that
supports unnamed temporary files and `0600` permissions. Keep the ZIP in private
storage; do not publish it or put it somewhere others can access. Import only ZIPs
you trust: they are not signed, and can contain credentials and network destinations.

The refresh checkbox is off by default. With it off, export uses
the existing local copies, including any local edits; they may be stale or differ
from the server. With it on, Calendar runs normal two-way CalDAV refresh before
capturing those calendars. This can upload local changes even if the later ZIP
write fails. The option does not trigger a URL subscription refresh.

Export reports included and skipped calendars. Failed refreshes are skipped,
with no stale fallback. Inaccessible or changing data, unresolved conflicts,
pending recovery, unmanaged online connections or an unsafe or missing CalDAV
password file can also cause skips. If all calendars are skipped, no ZIP is written.
Export snapshots one calendar at a time; it is not a point-in-time server backup.

## What is inside

| ZIP member | Contents |
| --- | --- |
| `manifest.json` | Newly generated inside the ZIP: format `quickshell-calendar-export`, version `1`, calendar ID, name, assigned color, visibility, type and member list |
| `calendars/<id>/data.json` | Original local event JSON |
| `calendars/<id>/source.ics` | Original imported ICS source |
| `calendars/<id>/resources/<name>.ics` | Original local ICS resources for a synced calendar or subscription |
| `calendars/<id>/password` | Exact bytes of the configured private CalDAV password file; no original path |

Each calendar includes only the members relevant to its type. For CalDAV,
the manifest stores `url`, `username`, `remoteId`, `remoteHref`, `intervalSeconds`
and `password` (the archive member path). For subscriptions, it stores `url`
and `intervalSeconds`. Original data retains recurrence, reminder, timezone
and other stored metadata.

The archive excludes `calendar-local.json`, saved color preset swatches, raw
pimsync configuration, generated caches/databases, conflict and recovery state,
and external files referenced by events. Assigned calendar colors are included.
Do not manually unpack the ZIP into Calendar's data directories.

## Restore calendars from ZIP

1. Open **Import** in **Manage calendars** and choose an export ZIP. Preview
   validates the entire ZIP without contacting any server.
2. For each occupied calendar ID, **Rename** or **Skip**. Existing online
   connections are skipped. If Calendar recognizes an exact match with a
   different color, choose whether to keep the current color or use the backup's.
3. Select **Import and sync** to restore all eligible calendars. For a CalDAV
   conflict, choose **Backup** or **Server** for the whole event or series.
   **Backup** can replace the matching server version. Events found on only
   one side stay, and import never sends deletes. If **Backup** is unavailable
   because it would remove part of a series, choose **Server** or skip that calendar.

Assigned colors and visibility are restored. Appearance and saved swatches
are unaffected. URL subscriptions fetch the current feed; the archived feed
snapshot stays in the ZIP. Connections that cannot be verified are skipped.
Calendar also skips new CalDAV restores if manual CalDAV configuration makes
duplicate connections impossible to rule out.

CalDAV passwords are created under `$XDG_CONFIG_HOME/pimsync/secrets/`
(default `~/.config/pimsync/secrets/`) with unique names and `0600` permissions.
The directory must be private (`0700`). Existing passwords are never overwritten.
Scheduled sync starts only after Calendar verifies a new read-only download and
its sync database.

If the report says **Server changes may already have occurred**, check the
server before retrying. Keep the ZIP and any reported recovery folders. The
affected restore is not automatically retried; do not remove recovery markers
until the server and local activation state have been inspected.

For a source checkout, build the native helper with
`make -C parse calendar-sync-helper` before using ZIP actions. It requires libarchive.
