function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function tooltipText(value, fallback) {
    return typeof value === "string" ? value.slice(0, 512).replace(/[\x00-\x1f\x7f]/g, " ") : fallback;
}

function defaultMediaFontSizes() {
    return { title: 14, artist: 13, lyrics: 14, highlightedLyrics: 16 };
}

const defaultMediaFontFamily = "Atkinson Hyperlegible Next";
const defaultLockscreenFontFamily = "BigBlueTermPlus Nerd Font Mono";

function defaultLyricsFont() {
    return { family: defaultMediaFontFamily, weight: 700 };
}

function outerLyricsFontDefaults(adjacent) {
    return { family: adjacent.family, weight: adjacent.weight, size: Math.max(1, adjacent.size - 3) };
}

const defaultTurntableSecondsPerRotation = 3.955;
const defaultTurntableBaseTintStrength = 0.10;
const defaultFloatingBackgroundBrightnessLimit = 0.25;
const defaultFloatingVolumeTintStrength = 0.2;
const defaultFloatingCavaTintStrength = 0.2;
const defaultHighlightedLyricsTintStrength = 0.15;
const defaultLyricsLineSpacing = 4;
const defaultLyricsFollowDelayMs = 5000;
const defaultNotificationHeaderSpacing = 8;

const lockscreenAnchors = [
    "top left", "top", "top center", "top right",
    "left", "center left", "center", "right", "center right",
    "bottom left", "bottom", "bottom center", "bottom right"
];

const fontWeightNames = {
    thin: 100,
    extralight: 200,
    light: 300,
    normal: 400,
    regular: 400,
    medium: 500,
    semibold: 600,
    demibold: 600,
    bold: 700,
    extrabold: 800,
    black: 900
};

function mediaFontWeight(value, fallback) {
    if (Number.isSafeInteger(value) && value >= 1 && value <= 1000)
        return value;
    if (typeof value === "string") {
        const weight = fontWeightNames[value.trim().toLowerCase()];
        if (typeof weight === "number")
            return weight;
    }
    return fallback;
}

function mediaName(value) {
    if (typeof value !== "string" || /[\x00-\x1f\x7f]/.test(value))
        return null;
    const name = value.trim();
    return name.length > 0 && name.length <= 256 ? name : null;
}

function isMediaFontSize(value) {
    return Number.isSafeInteger(value) && value >= 1 && value <= 32;
}

function applyMediaFont(font, resolved) {
    if (!isObject(font))
        return;
    resolved.family = mediaName(font.family) ?? resolved.family;
    resolved.weight = mediaFontWeight(font.weight, resolved.weight);
    if (resolved.size !== undefined && isMediaFontSize(font.size))
        resolved.size = font.size;
}

function resolveFontFamily(requested, available, fallback) {
    const families = available && typeof available.length === "number" ? available : [];
    const find = name => {
        const wanted = typeof name === "string" ? name.trim().toLowerCase() : "";
        if (wanted === "")
            return "";
        for (let index = 0; index < families.length; ++index) {
            const family = families[index];
            if (typeof family === "string" && family.toLowerCase() === wanted)
                return family;
        }
        return "";
    };
    return find(requested) || find(fallback);
}

function applyLockscreenPlacement(input, resolved, prefix) {
    const anchorKey = prefix + "Anchor";
    if (typeof input[anchorKey] === "string") {
        const anchor = input[anchorKey].trim().toLowerCase().replace(/\s+/g, " ");
        if (lockscreenAnchors.includes(anchor))
            resolved[anchorKey] = anchor;
    }
    const paddingKey = prefix + "Padding";
    if (isObject(input[paddingKey])) {
        for (const side of Object.keys(resolved[paddingKey])) {
            const value = input[paddingKey][side];
            if (Number.isFinite(value) && value >= 1)
                resolved[paddingKey][side] = value;
        }
    }
    const offsetKey = prefix + "Offset";
    if (isObject(input[offsetKey])) {
        for (const axis of Object.keys(resolved[offsetKey])) {
            const value = input[offsetKey][axis];
            if (Number.isFinite(value))
                resolved[offsetKey][axis] = value;
        }
    }
    const alignmentKey = prefix + "Alignment";
    const alignment = mediaName(input[alignmentKey])?.toLowerCase();
    if (alignment === "centered")
        resolved[alignmentKey] = "center";
    else if (["left", "center", "right"].includes(alignment))
        resolved[alignmentKey] = alignment;
}

function applyLockscreenSpacing(input, resolved) {
    if (!isObject(input))
        return;
    for (const key of Object.keys(resolved)) {
        const value = input[key];
        if (Number.isFinite(value) && value >= 0 && value <= Number.MAX_SAFE_INTEGER)
            resolved[key] = value;
    }
}

function resolveMetadataOrder(order) {
    const unused = new Set(["artist", "title", "icon"]);
    const rows = [];
    for (const entry of order) {
        if (!Array.isArray(entry))
            continue;
        const row = entry.filter(item => unused.delete(item));
        if (row.length > 0)
            rows.push(row);
        if (unused.size === 0)
            break;
    }
    return rows;
}

function resolveConfig(text, previous) {
    const lockscreenLyricsFont = { family: defaultLockscreenFontFamily, weight: 400, size: 22 };
    const settings = {
        panel: { width: 300, height: 900 },
        toast: { width: 350, height: 0 },
        background: { color: "#0f1416", opacity: 0.4 },
        colors: {},
        media: {
            cavaEnabled: true,
            playPauseCooldown_ms: 200,
            turntable_secondsPerRotation: defaultTurntableSecondsPerRotation,
            turntable_baseTintStrength: defaultTurntableBaseTintStrength,
            floatingMinimumWidth: null,
            floatingBackgroundOpacity: null,
            floating_backgroundBrightnessLimit: defaultFloatingBackgroundBrightnessLimit,
            floating_volumeTintStrength: defaultFloatingVolumeTintStrength,
            floating_cavaTintStrength: defaultFloatingCavaTintStrength,
            sourceNames: {},
            fontSizes: defaultMediaFontSizes(),
            titleFont: { family: defaultMediaFontFamily, weight: 700 },
            artistFont: { family: defaultMediaFontFamily, weight: 400 },
            lyricsFont: defaultLyricsFont(),
            highlightedLyricsFont: defaultLyricsFont(),
            highlightedLyricsTintStrength: defaultHighlightedLyricsTintStrength,
            lyricsLineSpacing: defaultLyricsLineSpacing,
            lyricsFollowDelay_ms: defaultLyricsFollowDelayMs,
            lockscreen: {
                monitor: null,
                lyricsAnchor: "center",
                lyricsPadding: { top: 1, right: 1, bottom: 1, left: 1 },
                lyricsOffset: { x: 0, y: 0 },
                lyricsAlignment: "right",
                lyricsViewportHeightPercent: 70,
                lyricsGaps: { outer: 30, inner: 41 },
                lyricsFont: lockscreenLyricsFont,
                highlightedLyricsFont: { family: defaultLockscreenFontFamily, weight: 400, size: 24 },
                outerLyricsFont: outerLyricsFontDefaults(lockscreenLyricsFont),
                metadataAnchor: "center",
                metadataPadding: { top: 1, right: 1, bottom: 1, left: 1 },
                metadataOffset: { x: 0, y: 0 },
                metadataAlignment: "center",
                metadataWidth: 350,
                metadataOrder: [["artist"], ["title", "icon"]],
                metadataSpacing: { items: 6, rows: 3 },
                artistFont: { family: defaultLockscreenFontFamily, weight: 400, size: 14 },
                titleFont: { family: defaultLockscreenFontFamily, weight: 400, size: 17 },
                playbackIconSize: 17
            }
        },
        padding: { left: 16, right: 16 },
        sections: [
            { id: "quickActions", enabled: true, spacingBefore: 12 },
            { id: "media", enabled: true, spacingBefore: 6 },
            { id: "sliders", enabled: true, spacingBefore: 12 },
            { id: "notifications", enabled: true, spacingBefore: 8, headerSpacing: defaultNotificationHeaderSpacing }
        ],
        quickActions: [],
        powerActions: [
            { id: "hibernate", tooltip: "Hibernate" },
            { id: "suspend", tooltip: "Suspend" },
            { id: "logout", tooltip: "Log out" },
            { id: "lock", tooltip: "Lock session" },
            { id: "reboot", tooltip: "Reboot" },
            { id: "poweroff", tooltip: "Power off" }
        ].map(action => ({
            id: action.id,
            tooltip: action.tooltip,
            enabled: true,
            command: action.id === "lock" ? "/usr/bin/loginctl lock-session" : "./power/actions/confirm.sh " + action.id
        })),
        sliders: [
            { type: "volume", length: 2, enabled: true },
            { type: "microphone", length: 1, enabled: true },
            { type: "brightness", length: 2, enabled: true }
        ]
    };
    let local;
    try {
        local = JSON.parse(text);
    } catch (_) {
        return previous || settings;
    }
    if (!isObject(local))
        return previous || settings;

    if (isObject(local.panel)) {
        for (const dimension of ["width", "height"]) {
            const value = local.panel[dimension];
            if (Number.isSafeInteger(value) && value > 0)
                settings.panel[dimension] = value;
        }
    }
    if (isObject(local.background)) {
        if (typeof local.background.color === "string" && /^#[0-9a-f]{6}$/i.test(local.background.color))
            settings.background.color = local.background.color;
        const opacity = local.background.opacity;
        if (typeof opacity === "number" && isFinite(opacity) && opacity >= 0 && opacity <= 1)
            settings.background.opacity = opacity;
    }
    if (isObject(local.toast)) {
        if (Number.isSafeInteger(local.toast.width) && local.toast.width > 0)
            settings.toast.width = local.toast.width;
        if (Number.isSafeInteger(local.toast.height) && local.toast.height >= 0)
            settings.toast.height = local.toast.height;
    }
    if (isObject(local.colors)) {
        for (const key of Object.keys(local.colors)) {
            const color = local.colors[key];
            if (typeof color === "string" && /^#(?:[0-9a-f]{6}|[0-9a-f]{8})$/i.test(color))
                settings.colors[key] = color;
        }
    }
    if (isObject(local.media) && typeof local.media.cavaEnabled === "boolean")
        settings.media.cavaEnabled = local.media.cavaEnabled;
    const cooldown = local.media?.playPauseCooldown_ms;
    if (Number.isInteger(cooldown) && cooldown >= 0 && cooldown <= 1000)
        settings.media.playPauseCooldown_ms = cooldown;
    const rotation = local.media?.turntable_secondsPerRotation;
    if (Number.isFinite(rotation) && rotation >= 0.1 && rotation <= 60)
        settings.media.turntable_secondsPerRotation = rotation;
    const tintStrength = local.media?.turntable_baseTintStrength;
    if (Number.isFinite(tintStrength) && tintStrength >= 0 && tintStrength <= 1)
        settings.media.turntable_baseTintStrength = tintStrength;
    const floatingWidth = local.media?.floatingMinimumWidth;
    // Repeat and Lyrics need 68 px together, plus 12 px on each side.
    if (Number.isSafeInteger(floatingWidth) && floatingWidth >= 92)
        settings.media.floatingMinimumWidth = floatingWidth;
    const floatingOpacity = local.media?.floatingBackgroundOpacity;
    if (Number.isFinite(floatingOpacity) && floatingOpacity >= 0 && floatingOpacity <= 1)
        settings.media.floatingBackgroundOpacity = floatingOpacity;
    const brightnessLimit = local.media?.floating_backgroundBrightnessLimit;
    if (Number.isFinite(brightnessLimit) && brightnessLimit >= 0 && brightnessLimit <= 1)
        settings.media.floating_backgroundBrightnessLimit = brightnessLimit;
    const volumeTintStrength = local.media?.floating_volumeTintStrength;
    if (Number.isFinite(volumeTintStrength) && volumeTintStrength >= 0 && volumeTintStrength <= 1)
        settings.media.floating_volumeTintStrength = volumeTintStrength;
    const cavaTintStrength = local.media?.floating_cavaTintStrength;
    if (Number.isFinite(cavaTintStrength) && cavaTintStrength >= 0 && cavaTintStrength <= 1)
        settings.media.floating_cavaTintStrength = cavaTintStrength;
    if (isObject(local.media) && isObject(local.media.sourceNames)) {
        const names = Object.create(null);
        for (const key of Object.keys(local.media.sourceNames)) {
            const name = local.media.sourceNames[key];
            if (key.trim() !== "" && key.length <= 256 && !/[\x00-\x1f\x7f]/.test(key)
                && typeof name === "string" && name.trim() !== "" && name.trim().length <= 128
                && !/[\x00-\x1f\x7f]/.test(name))
                names[key] = name.trim();
        }
        settings.media.sourceNames = names;
    }
    const fontSizes = local.media?.fontSizes;
    if (isObject(fontSizes)) {
        for (const key of Object.keys(settings.media.fontSizes)) {
            const size = fontSizes[key];
            if (isMediaFontSize(size))
                settings.media.fontSizes[key] = size;
        }
    }
    for (const key of ["titleFont", "artistFont", "lyricsFont", "highlightedLyricsFont"])
        applyMediaFont(local.media?.[key], settings.media[key]);

    const lockscreen = local.media?.lockscreen;
    if (isObject(lockscreen)) {
        const resolved = settings.media.lockscreen;
        resolved.monitor = mediaName(lockscreen.monitor);
        applyLockscreenPlacement(lockscreen, resolved, "lyrics");
        const percent = lockscreen.lyricsViewportHeightPercent;
        if (Number.isFinite(percent) && percent > 0 && percent <= 100)
            resolved.lyricsViewportHeightPercent = percent;
        applyLockscreenSpacing(lockscreen.lyricsGaps, resolved.lyricsGaps);
        applyMediaFont(lockscreen.lyricsFont, resolved.lyricsFont);
        applyMediaFont(lockscreen.highlightedLyricsFont, resolved.highlightedLyricsFont);
        resolved.outerLyricsFont = outerLyricsFontDefaults(resolved.lyricsFont);
        applyMediaFont(lockscreen.outerLyricsFont, resolved.outerLyricsFont);

        applyLockscreenPlacement(lockscreen, resolved, "metadata");
        applyLockscreenSpacing(lockscreen.metadataSpacing, resolved.metadataSpacing);
        if (Number.isFinite(lockscreen.metadataWidth) && lockscreen.metadataWidth >= 1)
            resolved.metadataWidth = lockscreen.metadataWidth;
        if (Array.isArray(lockscreen.metadataOrder))
            resolved.metadataOrder = resolveMetadataOrder(lockscreen.metadataOrder);
        applyMediaFont(lockscreen.artistFont, resolved.artistFont);
        applyMediaFont(lockscreen.titleFont, resolved.titleFont);
        if (isMediaFontSize(lockscreen.playbackIconSize))
            resolved.playbackIconSize = lockscreen.playbackIconSize;
    }
    const lyricsTintStrength = local.media?.highlightedLyricsTintStrength;
    if (Number.isFinite(lyricsTintStrength) && lyricsTintStrength >= 0 && lyricsTintStrength <= 1)
        settings.media.highlightedLyricsTintStrength = lyricsTintStrength;
    const lyricsLineSpacing = local.media?.lyricsLineSpacing;
    if (Number.isSafeInteger(lyricsLineSpacing) && lyricsLineSpacing >= 0)
        settings.media.lyricsLineSpacing = lyricsLineSpacing;
    const followDelay = local.media?.lyricsFollowDelay_ms;
    if (Number.isInteger(followDelay) && followDelay >= 0 && followDelay <= 2147483647)
        settings.media.lyricsFollowDelay_ms = followDelay;
    if (isObject(local.padding)) {
        const padding = Object.assign({}, settings.padding);
        for (const side of ["left", "right"]) {
            const value = local.padding[side];
            if (typeof value === "number" && isFinite(value) && value >= 0)
                padding[side] = value;
        }
        // Keep padding modest for compact control rows.
        if (padding.left + padding.right <= 64)
            settings.padding = padding;
    }
    if (Array.isArray(local.quickActions)) {
        settings.quickActions = local.quickActions.filter(entry => isObject(entry)
            && typeof entry.icon === "string" && entry.icon.trim() !== "" && entry.icon.length <= 128
            && !/[\x00-\x1f\x7f]/.test(entry.icon)
            && (entry.enabled === undefined || typeof entry.enabled === "boolean")
            && (entry.type === undefined || entry.type === "normal" || entry.type === "toggle")
            && (entry.active === undefined || typeof entry.active === "boolean"))
            .map(entry => {
                const action = {
                    id: ["network", "bluetooth", "vpn", "idle-inhibit", "localsend", "hyprsunset", "dnd"].includes(entry.id) ? entry.id : "",
                    enabled: entry.enabled === undefined ? true : entry.enabled,
                    icon: entry.icon.trim(),
                    tooltip: tooltipText(entry.tooltip, ""),
                    tooltipOn: tooltipText(entry.tooltipOn, null),
                    tooltipOff: tooltipText(entry.tooltipOff, null),
                    type: entry.type || "normal",
                    active: entry.active === true,
                    display: entry.display === "details" || (entry.id === "idle-inhibit" && entry.display !== "icon") ? "details" : "icon",
                    title: typeof entry.title === "string" ? entry.title.slice(0, 512).replace(/[\x00-\x1f\x7f]/g, " ") : "",
                    details: typeof entry.details === "string" ? entry.details.slice(0, 512).replace(/[\x00-\x1f\x7f]/g, " ") : ""
                };
                // Read legacy input during migration; explicit action fields always win.
                const options = Object.assign(Object.create(null), isObject(local[action.id]) ? local[action.id] : {}, entry);
                if (action.id === "vpn") {
                    const profile = options.defaultProfile;
                    action.defaultProfile = profile === undefined ? "CH-Zurich"
                        : typeof profile === "string" && profile.trim() !== "" && profile.length <= 256
                            && !/[\x00-\x1f\x7f]/.test(profile) ? profile : "";
                    action.profileNames = Object.create(null);
                    if (isObject(options.profileNames)) {
                        for (const key of Object.keys(options.profileNames)) {
                            const name = options.profileNames[key];
                            if (key.trim() !== "" && key.length <= 256 && !/[\x00-\x1f\x7f]/.test(key)
                                && typeof name === "string" && name.trim() !== "" && name.trim().length <= 128
                                && !/[\x00-\x1f\x7f]/.test(name))
                                action.profileNames[key] = name.trim();
                        }
                    }
                } else if (action.id === "localsend") {
                    const path = options.scriptPath;
                    action.scriptPath = path === undefined ? "~/.config/nftables/scripts/localsend-mode.py"
                        : typeof path === "string" && /^(?:\/|~\/).+/.test(path)
                            && path.length <= 4096 && !/[\x00-\x1f\x7f]/.test(path) ? path : "";
                } else if (action.id === "hyprsunset") {
                    action.temperature = Number.isSafeInteger(entry.temperature) && entry.temperature >= 1000 && entry.temperature <= 20000
                        ? entry.temperature : 4500;
                }
                return action;
            });
    }
    // Unchanged actions keep their preview state when other settings reload.
    if (previous && JSON.stringify(settings.quickActions) === JSON.stringify(previous.quickActions))
        settings.quickActions = previous.quickActions;
    if (Array.isArray(local.powerActions)) {
        const defaults = settings.powerActions;
        settings.powerActions = [];
        for (const entry of local.powerActions) {
            if (!isObject(entry) || (entry.enabled !== undefined && typeof entry.enabled !== "boolean"))
                continue;
            const fallback = defaults.find(action => action.id === entry.id);
            if (!fallback || settings.powerActions.some(action => action.id === entry.id))
                continue;
            const command = entry.command === undefined ? fallback.command : entry.command;
            settings.powerActions.push({
                id: entry.id,
                tooltip: tooltipText(entry.tooltip, fallback.tooltip),
                enabled: entry.enabled === undefined ? true : entry.enabled,
                command: typeof command === "string" && command.length <= 8192 && !command.includes("\u0000") ? command : ""
            });
        }
    }
    if (previous && JSON.stringify(settings.powerActions) === JSON.stringify(previous.powerActions))
        settings.powerActions = previous.powerActions;
    if (Array.isArray(local.sliders)) {
        settings.sliders = local.sliders.filter(entry => isObject(entry)
            && ["volume", "microphone", "brightness"].includes(entry.type)
            && (entry.enabled === undefined || typeof entry.enabled === "boolean"))
            .map(entry => ({
                type: entry.type,
                length: entry.length === 1 || entry.length === 2 ? entry.length : (entry.type === "microphone" ? 1 : 2),
                enabled: entry.enabled === undefined ? true : entry.enabled
            }));
    }
    if (previous && JSON.stringify(settings.sliders) === JSON.stringify(previous.sliders))
        settings.sliders = previous.sliders;
    if (Array.isArray(local.sections)) {
        const defaults = settings.sections;
        settings.sections = [];
        for (const entry of local.sections) {
            if (!isObject(entry))
                continue;
            const fallback = defaults.find(section => section.id === entry.id);
            if (!fallback || settings.sections.some(section => section.id === entry.id))
                continue;
            const section = {
                id: entry.id,
                enabled: typeof entry.enabled === "boolean" ? entry.enabled : true,
                spacingBefore: Number.isSafeInteger(entry.spacingBefore) && entry.spacingBefore >= 0 ? entry.spacingBefore : fallback.spacingBefore
            };
            if (entry.id === "notifications") {
                const spacing = entry.headerSpacing;
                section.headerSpacing = Number.isSafeInteger(spacing) && spacing >= 0 ? spacing : fallback.headerSpacing;
            }
            settings.sections.push(section);
        }
    }
    if (previous && JSON.stringify(settings.sections) === JSON.stringify(previous.sections))
        settings.sections = previous.sections;
    return settings;
}
