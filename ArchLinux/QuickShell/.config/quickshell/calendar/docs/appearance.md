# Appearance overrides

Available in **0.1.4** or later. Create `~/.config/quickshell/calendar-local.json`
**beside** `calendar/`, not inside it, even if `XDG_CONFIG_HOME` points elsewhere.
Calendar reads this file but never writes it.

## Complete defaults

Copy this JSON, then change or keep only the settings you want to override.

```json
{
  "colors": {
    "background": "#101217",
    "surface": "#171a21",
    "surfaceRaised": "#1e222b",
    "border": "#2a303b",
    "grid": "#252b35",
    "text": "#e7e9ee",
    "textMuted": "#969daa",
    "accent": "#8ba7d6",
    "warning": "#c9ad7b",
    "currentTime": "#d98282",
    "holiday": "#b5aa96",
    "months": [
      "#60a5fa", "#818cf8", "#a78bfa", "#e879f9",
      "#f472b6", "#fb7185", "#fb923c", "#fbbf24",
      "#a3e635", "#4ade80", "#2dd4bf", "#22d3ee"
    ]
  },
  "fonts": {
    "regular": "Atkinson Hyperlegible Next",
    "mono": "JetBrainsMono Nerd Font"
  },
  "window": {
    "maxWidth": 1020,
    "screenWidthPercent": 75,
    "height": 780,
    "opacity": 0.9,
    "bottomCornerRadius": 12,
    "animationDurationMs": 220
  },
  "layout": {
    "cornerRadius": 7,
    "headerGroupSpacing": 8,
    "legendItemSpacing": 8,
    "legendDotSpacing": 7,
    "eventCardTextSpacing": 2
  },
  "views": {
    "defaultView": "week",
    "weekZoomPercent": 70,
    "monthWeeksPerPage": 3,
    "agendaZoomPercent": 100,
    "weekInitialScrollTime": "07:30"
  }
}
```

## Applying changes

Save while Calendar is running. Most settings apply live without closing open forms
or resetting unrelated zoom and scroll positions. Removing a key restores its default;
deleting the file restores all defaults.

Use JSON without comments or trailing commas (limit: 65,536 JavaScript characters).
An unreadable file or malformed JSON keeps the last accepted settings. Invalid fields
keep their previous values while other valid fields apply. Unknown keys are ignored.
Quickshell reports these problems under `Calendar appearance:`.

## Accepted values and scope

### Colors and fonts

Colors accept `#rrggbb` or Qt `#aarrggbb` (**alpha first**). `months` takes 12
colors, January through December. `currentTime` also styles error and conflict
indicators; `warning` styles amber warnings. Existing tint opacities are unchanged.

Font family names must be nonempty strings of at most 256 characters with no control
characters. Qt falls back if a family is missing. Font sizes and text that uses the
system font are unchanged.

### Window

| Key | Accepted range | Meaning |
| --- | --- | --- |
| `maxWidth` | integer 320–8192 | Width cap, pixels |
| `screenWidthPercent` | number 10–100 | Percentage of the selected screen width |
| `height` | integer 300–8192 | Height, pixels |
| `opacity` | number 0.1–1 | Opacity of the entire composited panel, including text |
| `bottomCornerRadius` | integer 0–128 | Bottom corners, pixels; top corners stay square |
| `animationDurationMs` | integer 0–5000 | Show/hide duration; 0 disables animation |

Width is `min(maxWidth, round(screenWidth * screenWidthPercent / 100))`.
Changed animation duration applies on the next show or hide.

### Layout

All values are integer pixels. `cornerRadius`, `headerGroupSpacing`,
`legendItemSpacing` and `legendDotSpacing` accept 0–64;
`eventCardTextSpacing` accepts 0–32.

- `cornerRadius`: shared theme corners, not every rounded element.
- `headerGroupSpacing`: gaps between the main header groups.
- `legendItemSpacing`: vertical gaps between calendar legend entries.
- `legendDotSpacing`: gap between each legend dot and its label.
- `eventCardTextSpacing`: vertical gaps inside Week event cards.

### View defaults

| Key | Accepted values | When applied |
| --- | --- | --- |
| `defaultView` | `"week"`, `"month"`, `"agenda"` | Next Calendar process start only |
| `weekZoomPercent` | integer 50–150 | Startup, when this setting changes, or Week zoom reset |
| `monthWeeksPerPage` | integer 2–6 | Startup, when this setting changes, or Month zoom reset |
| `agendaZoomPercent` | integer 50–150 | Startup, when this setting changes, or Agenda zoom reset |
| `weekInitialScrollTime` | valid 24-hour `"HH:mm"` | Week creation, when this setting changes, or Week position reset |

Right-click **Today** to reset the current view's zoom to its configured default.
Week start, 24-hour format, the 14-day Agenda range and event/reminder behavior
are not configurable here.

## Data stays separate

Appearance overrides and [saved swatches](maintenance.md#saved-color-presets) are
separate from calendar data. [ZIP backups](export.md) include each calendar's assigned
color, not either preferences file.
