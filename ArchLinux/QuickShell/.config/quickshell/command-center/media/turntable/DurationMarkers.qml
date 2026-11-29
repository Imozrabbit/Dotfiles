pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    objectName: "mediaTurntableDurationMarkers"

    required property real duration
    readonly property real wholeSeconds: Number.isFinite(duration) && duration > 0 ? Math.max(1, Math.floor(duration)) : 0

    width: 715
    height: 700
    transformOrigin: Item.TopLeft
    visible: markers.count > 0
    Accessible.role: Accessible.StaticText
    Accessible.name: qsTr("Track duration: %1 minutes, %2 seconds").arg(Math.floor(root.wholeSeconds / 60)).arg(root.wholeSeconds % 60)

    function clearsVinyl(x: real, y: real, radius: real, square: bool): bool {
        // On the lower-right deck, the square's top-left corner is nearest the record.
        const dx = x - 335;
        const dy = y - 345;
        return square ? Math.hypot(dx - radius, dy - radius) >= 303 : Math.hypot(dx, dy) >= 303 + radius;
    }

    function layout(seconds: real): var {
        const result = [];
        const fullRadius = 14;
        const minimumRadius = 6;
        const step = 2 * fullRadius + 15;
        const firstX = 655;
        const baseY = 635;
        let x = firstX;
        let remaining = seconds;

        for (const unit of [300, 60]) {
            const square = unit === 300;
            while (remaining >= unit) {
                const count = remaining >= 3 * unit ? 2 : 1;
                for (let row = 0; row < count; row++) {
                    const y = baseY - row * step;
                    if (!root.clearsVinyl(x, y, fullRadius, square))
                        return [];
                    const doubled = remaining >= 2 * unit;
                    result.push({
                        x,
                        y,
                        radius: fullRadius,
                        square,
                        doubled
                    });
                    remaining -= doubled ? 2 * unit : unit;
                }
                x -= step;
            }
        }
        if (remaining > 0) {
            const radius = minimumRadius + (fullRadius - minimumRadius) * remaining / 60;
            const inset = result.length > 0 ? fullRadius - radius : 0;
            x += inset;
            const y = baseY + inset;
            if (!root.clearsVinyl(x, y, radius, false))
                return [];
            result.push({
                x,
                y,
                radius,
                square: false,
                doubled: false
            });
        }
        return result;
    }

    Repeater {
        id: markers
        model: root.layout(root.wholeSeconds)
        delegate: Rectangle {
            id: marker
            objectName: "mediaTurntableDurationMarker"
            required property var modelData

            x: modelData.x - modelData.radius
            y: modelData.y - modelData.radius
            width: 2 * modelData.radius
            height: width
            radius: modelData.square ? 0 : modelData.radius
            color: "#8f959c"

            Rectangle {
                anchors.centerIn: parent
                width: 11
                height: width
                radius: width / 2
                color: "#000"
                visible: marker.modelData.doubled
            }
        }
    }
}
