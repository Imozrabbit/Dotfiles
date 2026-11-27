pragma ComponentBehavior: Bound
import QtQuick
import "../../common/Theme.js" as Theme

Canvas {
    id: root

    property var levels: []
    property var themeColors: Theme.colors
    property color artworkTint: "transparent"
    property real radius: 0
    property real compactWidth: width
    readonly property real referenceWidth: compactWidth > 0 ? Math.min(width, compactWidth) : width
    // Bound paint work even when a very narrow card is enlarged across a wide screen.
    readonly property int columnLimit: 320
    readonly property int columnCount: referenceWidth > 0 ? Math.min(columnLimit, Math.floor(width / referenceWidth * 20)) : 0
    readonly property real columnPitch: Math.max(referenceWidth / 20, width / columnLimit)
    readonly property color themeColor: root.themeColors.mediaSpectrum
    readonly property color spectrumColor: root.artworkTint.a > 0 ? Qt.alpha(root.artworkTint, root.themeColor.a) : root.themeColor
    readonly property real hueOffset: Math.random()
    // Step around the hue wheel so neighbors differ without flickering between frames.
    readonly property var peakColors: Array.from({
        length: root.columnCount
    }, (_, column) => Qt.hsla((root.hueOffset + column * 0.381966) % 1, 0.78, 0.65, root.themeColor.a))
    readonly property bool valid: {
        if (!root.levels || root.levels.length !== 16)
            return false;
        for (let index = 0; index < 16; ++index) {
            const level = root.levels[index];
            if (typeof level !== "number" || !Number.isFinite(level) || level < 0 || level > 1)
                return false;
        }
        return true;
    }
    visible: root.valid && width > 0 && height > 0
    opacity: 0.12
    antialiasing: true

    onLevelsChanged: if (visible)
        requestPaint()
    onSpectrumColorChanged: if (visible)
        requestPaint()
    onRadiusChanged: requestPaint()
    onCompactWidthChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onAvailableChanged: if (available)
        requestPaint()
    onVisibleChanged: if (visible)
        requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        if (!root.valid)
            return;
        const r = Math.max(0, Math.min(root.radius, width / 2, height / 2));
        ctx.save();
        ctx.beginPath();
        ctx.roundedRect(0, 0, width, height, r, r);
        ctx.clip();

        const rows = Math.max(1, Math.min(24, Math.floor(height / 8)));
        const columns = root.columnCount;
        const cellWidth = root.columnPitch;
        const cellHeight = height / rows;
        const gapX = Math.min(3, cellWidth / 4);
        const gapY = Math.min(2, cellHeight / 4);
        const blockWidth = cellWidth - gapX;
        const blockHeight = cellHeight - gapY;
        const left = (width - columns * cellWidth + gapX) / 2;
        const lastBand = root.levels.length - 1;
        ctx.beginPath();
        for (let column = 0; column < columns; ++column) {
            // Resample the existing CAVA feed rather than restarting it on resize.
            const band = column * lastBand / (columns - 1);
            const index = Math.floor(band);
            const level = root.levels[index] + (root.levels[Math.min(lastBand, index + 1)] - root.levels[index]) * (band - index);
            const blocks = Math.round(level * rows);
            if (blocks === 0)
                continue;
            const x = left + column * cellWidth;
            for (let row = 1; row < blocks; ++row)
                ctx.rect(x, height - row * cellHeight + gapY, blockWidth, blockHeight);
            ctx.fillStyle = root.peakColors[column];
            ctx.fillRect(x, height - blocks * cellHeight + gapY, blockWidth, blockHeight);
        }
        ctx.fillStyle = root.spectrumColor;
        ctx.fill();
        ctx.restore();
    }
}
