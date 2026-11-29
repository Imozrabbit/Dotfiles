pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

Item {
    id: root

    required property int decodeSide
    required property real secondsPerRotation
    required property real baseTintStrength
    property real trackDuration: 0
    property string deckSvg: ""
    property color artworkColor: "transparent"
    property url artUrl
    property bool active: false
    property bool playing: false
    readonly property bool ready: deck.status === Image.Ready && arm.status === Image.Ready
    readonly property int artStatus: albumArt.status
    readonly property bool animate: root.active && root.visible && root.width > 0 && root.height > 0 && root.Window.window?.visible === true
    // arm.svg already contains the 80.2° parked rotation.
    readonly property real playAngle: 20.298
    readonly property size deckDecodeSize: Qt.size(root.decodeSide, Math.round(root.decodeSide * 700 / 715))
    visible: ready

    function tintedDeckSource(): url {
        const tint = root.artworkColor;
        const strength = root.baseTintStrength;
        if (strength === 0 || albumArt.status !== Image.Ready || tint.a === 0 || (tint.r === tint.g && tint.g === tint.b))
            return "";

        // Add a little of the artwork's hue without adding its brightness to the plate.
        const gray = (tint.r + tint.g + tint.b) / 3;
        const shade = (base, channel) => Math.max(0, Math.min(1, base + strength * (channel - gray)));
        const svg = root.deckSvg.replace(/<linearGradient id="plateFinish"[^>]*>[\s\S]*?<\/linearGradient>/, plate => plate.replace(/stop-color="(#[\da-f]{6})"/gi, (_, hex) => {
                const base = Qt.color(hex);
                return 'stop-color="' + Qt.rgba(shade(base.r, tint.r), shade(base.g, tint.g), shade(base.b, tint.b), 1) + '"';
            }));
        return svg !== root.deckSvg ? "data:image/svg+xml," + encodeURIComponent(svg) : "";
    }

    Item {
        id: stage
        readonly property real unit: Math.min(root.width / 715, root.height / 700)
        anchors.centerIn: parent
        width: 715 * unit
        height: 700 * unit

        Rectangle {
            id: record
            objectName: "mediaTurntableRecord"
            x: 335 * stage.unit - width / 2
            y: 345 * stage.unit - height / 2
            // The opaque deck hides the square except for the circular label cutout.
            width: 436 * stage.unit
            height: width
            clip: true
            color: "#121417"

            Image {
                objectName: "mediaTurntableFallbackLabel"
                anchors.fill: parent
                source: "../../assets/turntable/label.svg"
                visible: albumArt.status !== Image.Ready
            }

            Image {
                id: albumArt
                objectName: "mediaTurntableAlbumArt"
                anchors.fill: parent
                source: root.artUrl
                sourceSize: Qt.size(root.decodeSide, root.decodeSide)
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
            }

            NumberAnimation on rotation {
                property real startAngle: 0
                from: startAngle
                to: startAngle + 360
                duration: Math.round(root.secondsPerRotation * 1000)
                loops: Animation.Infinite
                running: root.animate && root.playing
                onRunningChanged: if (!running)
                    startAngle = record.rotation % 360
                // Otherwise Qt applies a new duration only on the next rotation.
                onDurationChanged: if (running)
                    restart()
            }
        }

        Image {
            id: deck
            anchors.fill: parent
            source: "../../assets/turntable/deck.svg"
            sourceSize: root.deckDecodeSize
            visible: !tintedDeck.visible
        }

        Image {
            id: tintedDeck
            objectName: "mediaTurntableTintedDeck"
            anchors.fill: deck
            source: root.tintedDeckSource()
            sourceSize: root.deckDecodeSize
            visible: status === Image.Ready
        }

        DurationMarkers {
            duration: root.trackDuration
            scale: stage.unit
        }

        Image {
            id: arm
            objectName: "mediaTurntableArm"
            anchors.fill: parent
            source: "../../assets/turntable/arm.svg"
            sourceSize: root.deckDecodeSize
            transform: Rotation {
                id: pivot
                origin.x: 640 * stage.unit
                origin.y: 105 * stage.unit
                angle: root.playing ? root.playAngle : 0
            }
        }
    }

    // Only transitions between visible playback states should animate.
    state: !root.animate ? "" : root.playing ? "playing" : "paused"
    states: [
        State {
            name: "playing"
            PropertyChanges {
                pivot.angle: root.playAngle
            }
        },
        State {
            name: "paused"
            PropertyChanges {
                pivot.angle: 0
            }
        }
    ]
    transitions: Transition {
        from: "playing"
        to: "paused"
        reversible: true
        NumberAnimation {
            target: pivot
            property: "angle"
            duration: 300
            easing.type: Easing.InOutCubic
        }
    }
}
