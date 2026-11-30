pragma ComponentBehavior: Bound
import QtQuick

Canvas {
    id: s
    // Public API
    property var samples: []          // array of numbers
    property bool fixedScale: false   // 0–1 for normalized samples
    property color lineColor
    property real lineWidth

    // Padding inside the graph
    property int pad: 2

    onSamplesChanged: requestPaint()
    onFixedScaleChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);

        const n = samples.length;
        if (n < 2)
            return;
        const minV = fixedScale ? 0 : Math.min(...samples);
        const maxV = fixedScale ? 1 : Math.max(...samples);
        const range = (maxV - minV) || 1;

        const w = width - 2 * pad;
        const h = height - 2 * pad;
        if (w <= 1 || h <= 1)
            return;
        ctx.lineWidth = lineWidth;
        ctx.strokeStyle = lineColor;
        ctx.lineJoin = "round";
        ctx.lineCap = "round";

        ctx.beginPath();

        for (let i = 0; i < n; i++) {
            const x = pad + (w * i) / (n - 1);
            const t = (samples[i] - minV) / range;
            const y = pad + h * (1 - t);

            if (i === 0)
                ctx.moveTo(x, y);
            else
                ctx.lineTo(x, y);
        }

        ctx.stroke();
    }
}
