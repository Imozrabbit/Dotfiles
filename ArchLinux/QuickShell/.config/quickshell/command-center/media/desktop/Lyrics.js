.pragma library

function pathFor(trackUrl, home) {
    if (typeof trackUrl !== "string" || !home.startsWith("/"))
        return "";
    const localUrl = /^file:\/\/(?:localhost)?(\/[^?#]*)$/.exec(trackUrl);
    let path = trackUrl;
    if (localUrl) {
        try {
            path = decodeURIComponent(localUrl[1]);
        } catch (_) {
            return "";
        }
    }
    const music = home + "/Music/";
    const library = music + "Apple Music/";
    if (!path.startsWith(library))
        return "";
    const relative = path.slice(library.length);
    if (relative.includes("\0") || relative.split("/").some(part => !part || part === "." || part === ".."))
        return "";
    return music + "lyrics/Apple Music/" + relative.replace(/\.[^./]+$/, "") + ".lrc";
}

function parse(text) {
    // shortcut: ignore oversized lyrics; use a size-limited reader if large files need support.
    if (!text || text.length > 262144)
        return [];
    const shift = Number(/^\[offset:\s*([+-]?\d+)\s*\]/im.exec(text)?.[1]);
    const offset = Number.isSafeInteger(shift) ? shift : 0;
    const stamp = /\[(\d{1,3}):([0-5]\d)(?:\.(\d{1,3}))?\]/gy;
    const lines = [];
    for (const row of text.split("\n")) {
        const line = row.trim();
        const times = [];
        stamp.lastIndex = 0;
        let end = 0;
        let match;
        while ((match = stamp.exec(line))) {
            times.push(Number(match[1]) * 60000 + Number(match[2]) * 1000
                + Number((match[3] ?? "").padEnd(3, "0")) - offset);
            end = stamp.lastIndex;
        }
        const lyric = line.slice(end).trim();
        if (/^\[\d+:/.test(lyric))
            continue;
        for (const time of times)
            lines.push({ time, text: lyric });
    }
    return lines.some(line => line.text !== "") ? lines.sort((a, b) => a.time - b.time) : [];
}

function indexAt(lines, time) {
    if (!Number.isFinite(time) || time < 0)
        return -1;
    for (let index = lines.length - 1; index >= 0; --index) {
        if (lines[index].time <= time)
            return index;
    }
    return -1;
}
