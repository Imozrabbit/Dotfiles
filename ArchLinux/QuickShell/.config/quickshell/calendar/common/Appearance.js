.import "ColorPresets.js" as ColorPresets

function object(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value)
}

function valid(group, key, value) {
    if (group === "colors")
        return key === "months" ? Array.isArray(value) && value.length === 12 && value.every(color => ColorPresets.normalizeColor(color)) : ColorPresets.normalizeColor(value) !== ""
    if (group === "fonts")
        return typeof value === "string" && value.trim().length > 0 && value.length <= 256 && !/[\x00-\x1f\x7f]/.test(value)
    if (key === "defaultView")
        return ["week", "month", "agenda"].includes(value)
    if (key === "weekInitialScrollTime")
        return typeof value === "string" && /^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(value)
    const limits = {
        maxWidth: [320, 8192], screenWidthPercent: [10, 100], height: [300, 8192],
        opacity: [0.1, 1], bottomCornerRadius: [0, 128], animationDurationMs: [0, 5000],
        cornerRadius: [0, 64], headerGroupSpacing: [0, 64], legendItemSpacing: [0, 64],
        legendDotSpacing: [0, 64], eventCardTextSpacing: [0, 32],
        weekZoomPercent: [50, 150], monthWeeksPerPage: [2, 6], agendaZoomPercent: [50, 150]
    }
    const range = limits[key]
    return range && typeof value === "number" && Number.isFinite(value)
        && value >= range[0] && value <= range[1]
        && (key === "opacity" || key === "screenWidthPercent" || Number.isInteger(value))
}

function changes(before, after) {
    const changed = []
    for (const group of Object.keys(after))
        for (const key of Object.keys(after[group]))
            if (JSON.stringify(before[group][key]) !== JSON.stringify(after[group][key]))
                changed.push(group + "." + key)
    return changed
}

function parse(text, defaults, previous) {
    previous = previous || defaults
    let document
    try {
        if (typeof text !== "string" || text.length > 65536)
            throw new Error("Appearance file exceeds 64 KiB")
        document = JSON.parse(text)
        if (!object(document))
            throw new Error("Appearance settings must be an object")
    } catch (error) {
        return {ok: false, values: previous, errors: ["Could not read appearance JSON: " + error.message], changed: []}
    }
    const values = {}
    const errors = []
    const own = (value, key) => Object.prototype.hasOwnProperty.call(value, key)
    for (const group of Object.keys(document))
        if (!own(defaults, group))
            errors.push("Unknown appearance group " + JSON.stringify(group).slice(0, 80))
    for (const group of Object.keys(defaults)) {
        const supplied = own(document, group)
        const source = supplied ? document[group] : {}
        if (!object(source)) {
            errors.push("Invalid appearance group " + group)
            values[group] = Object.assign({}, previous[group])
            continue
        }
        values[group] = {}
        for (const key of Object.keys(source))
            if (!own(defaults[group], key))
                errors.push("Unknown appearance setting " + group + "." + JSON.stringify(key).slice(0, 80))
        for (const key of Object.keys(defaults[group])) {
            let value = own(source, key) ? source[key] : defaults[group][key]
            if (!valid(group, key, value)) {
                errors.push("Invalid appearance setting " + group + "." + key)
                value = previous[group][key]
            } else if (group === "colors") {
                value = key === "months" ? value.map(ColorPresets.normalizeColor) : ColorPresets.normalizeColor(value)
            }
            values[group][key] = value
        }
    }
    return {ok: true, values, errors, changed: changes(previous, values)}
}

if (typeof module !== "undefined")
    module.exports = {parse, changes}
