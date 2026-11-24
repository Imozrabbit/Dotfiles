function validWindow(value) {
    return value === null || value && typeof value.usedPercent === "number" && isFinite(value.usedPercent) && value.usedPercent >= 0
        && (value.resetAt === null || Number.isSafeInteger(value.resetAt) && value.resetAt >= 0);
}

function parseStatus(text) {
    let data;
    try {
        data = JSON.parse(text);
    } catch (_) {
        return null;
    }
    if (!data || !["openai", "go"].includes(data.provider) || typeof data.plan !== "string"
        || typeof data.allowed !== "boolean" || typeof data.limitReached !== "boolean"
        || !Number.isSafeInteger(data.fetchedAt) || data.fetchedAt <= 0
        || !validWindow(data.fiveHour) || !validWindow(data.weekly)
        || data.monthly !== undefined && data.monthly !== null && !validWindow(data.monthly)
        || !data.fiveHour && !data.weekly && !data.monthly)
        return null;
    data.monthly = data.monthly ?? null;
    if (!Number.isSafeInteger(data.creditBalance) || data.creditBalance < 0)
        data.creditBalance = null;
    if (!Number.isSafeInteger(data.bankedResets) || data.bankedResets < 0)
        data.bankedResets = null;
    return data;
}

function remaining(window) {
    return window ? Math.max(0, Math.min(100, 100 - window.usedPercent)) : null;
}

function bankedResetsText(count) {
    if (!Number.isSafeInteger(count) || count < 0)
        return "Unavailable";
    const filled = Math.min(count, 5);
    return Array(filled).fill("●").concat(Array(5 - filled).fill("○")).join(" ")
        + (count > 5 ? " +" + (count - 5) : "");
}

const tiers = {
    "5h": ["fiveHour", "󰔛"],
    week: ["weekly", "󰨳"],
    month: ["monthly", "󰃭"]
};

function displayText(display, snapshot, available) {
    const configured = Array.isArray(display) ? display.filter(tier => tiers[tier]) : [];
    const selected = configured.length ? configured : ["5h", "week", "month"].filter(tier => snapshot && snapshot[tiers[tier][0]]);
    if (!selected.length)
        return "N/A";
    return selected.map(tier => {
        const [name, icon] = tiers[tier];
        const left = available && snapshot ? remaining(snapshot[name]) : null;
        return icon + " " + (left === null ? "N/A" : Math.round(left) + "%");
    }).join(" · ");
}

function countdown(resetAt, now) {
    if (resetAt === null || resetAt === undefined)
        return "unknown";
    if (resetAt <= now)
        return "reset due";
    const seconds = Math.ceil((resetAt - now) / 1000);
    const days = Math.floor(seconds / 86400);
    const hours = Math.floor(seconds / 3600) % 24;
    const minutes = Math.floor(seconds / 60) % 60;
    if (days > 0)
        return days + "d " + hours + "h " + minutes + "m";
    return (hours > 0 ? hours + "h " : "") + minutes + "m " + seconds % 60 + "s";
}
