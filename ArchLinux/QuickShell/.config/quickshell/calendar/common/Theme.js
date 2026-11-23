var fontMono = "JetBrainsMono Nerd Font"
var font = "Atkinson Hyperlegible Next"
var background = "#101217"
var surface = "#171a21"
var surfaceRaised = "#1e222b"
var border = "#2a303b"
var grid = "#252b35"
var text = "#e7e9ee"
var textMuted = "#969daa"
var accent = "#8ba7d6"
var warning = "#c9ad7b"
var currentTime = "#d98282"
var radius = 7
var spacing = 8
var holiday = "#b5aa96"
var monthColors = ["#60a5fa", "#818cf8", "#a78bfa", "#e879f9", "#f472b6", "#fb7185", "#fb923c", "#fbbf24", "#a3e635", "#4ade80", "#2dd4bf", "#22d3ee"]
var window = {maxWidth: 1020, screenWidthPercent: 75, height: 780, opacity: 0.9, bottomCornerRadius: 12, animationDurationMs: 220}
var layout = {cornerRadius: radius, headerGroupSpacing: spacing, legendItemSpacing: 8, legendDotSpacing: 7, eventCardTextSpacing: 2}
var views = {defaultView: "week", weekZoomPercent: 70, monthWeeksPerPage: 3, agendaZoomPercent: 100, weekInitialScrollTime: "07:30"}

function defaultConfig() {
    return {
        colors: {background, surface, surfaceRaised, border, grid, text, textMuted, accent, warning, currentTime, holiday, months: monthColors.slice()},
        fonts: {regular: font, mono: fontMono},
        window: Object.assign({}, window),
        layout: Object.assign({}, layout),
        views: Object.assign({}, views)
    }
}
