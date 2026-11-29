pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: root

    required property var lines
    required property int lineIndex
    required property font lyricFont
    required property font highlightedLyricFont
    required property color lyricColor
    required property color highlightedLyricColor
    required property real lineSpacing
    required property int followDelayMs
    required property bool seekable
    required property var trackKey
    required property real duration
    signal seekRequested(var trackKey, real ratio)

    onLineIndexChanged: if (view.followPlayback)
        Qt.callLater(view.centerLyric)
    onLyricFontChanged: view.recenterAfterLayout()
    onHighlightedLyricFontChanged: view.recenterAfterLayout()
    onTrackKeyChanged: {
        view.pendingCenterIndex = -1;
        view.recenterAfterLayout();
    }

    ListView {
        id: view
        objectName: "mediaLyricsViewport"
        anchors.fill: parent
        model: root.lines
        currentIndex: -1
        keyNavigationEnabled: false
        clip: true
        reuseItems: true
        spacing: root.lineSpacing
        // Keep the first and last lyrics eligible for centering.
        topMargin: height / 2
        bottomMargin: height / 2

        property bool followPlayback: true
        property int pendingCenterIndex: -1
        property int followedIndex: -1

        function recenterAfterLayout(): void {
            followedIndex = -1;
            Qt.callLater(centerLyric);
        }

        function centerLyric(): void {
            scroll.stop();
            if (!followPlayback || count === 0)
                return;
            const requestedIndex = pendingCenterIndex >= 0 ? pendingCenterIndex : root.lineIndex;
            pendingCenterIndex = -1;
            forceLayout();
            const index = Math.min(count - 1, Math.max(0, requestedIndex));
            const next = followedIndex >= 0 && index === followedIndex + 1 ? itemAtIndex(index) : null;
            followedIndex = index;
            if (next) {
                const centerY = next.y + (next.height - height) / 2;
                if (Math.abs(centerY - contentY) <= height) {
                    scroll.to = centerY;
                    scroll.start();
                    return;
                }
            }
            positionViewAtIndex(index, ListView.Center);
        }

        onModelChanged: {
            pendingCenterIndex = -1;
            recenterAfterLayout();
        }
        onWidthChanged: recenterAfterLayout()
        onHeightChanged: recenterAfterLayout()
        onSpacingChanged: recenterAfterLayout()
        onMovementStarted: {
            followDelay.stop();
            followPlayback = false;
            pendingCenterIndex = -1;
            scroll.stop();
        }
        onMovementEnded: if (!followPlayback)
            followDelay.restart()
        Component.onCompleted: recenterAfterLayout()

        Timer {
            id: followDelay
            interval: root.followDelayMs
            onTriggered: {
                view.followPlayback = true;
                view.recenterAfterLayout();
            }
        }

        NumberAnimation {
            id: scroll
            target: view
            property: "contentY"
            duration: 250
            easing.type: Easing.OutCubic
        }

        delegate: Text {
            id: lyric
            required property int index
            required property var modelData
            readonly property bool highlighted: index === root.lineIndex
            readonly property real time: modelData.time
            readonly property bool canJump: root.seekable && root.duration > 0 && text !== "" && Number.isFinite(time) && time < root.duration * 1000

            width: view.width
            text: modelData.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            font: lyric.highlighted ? root.highlightedLyricFont : root.lyricFont
            color: lyric.highlighted ? root.highlightedLyricColor : root.lyricColor
            opacity: lyric.highlighted ? 1 : 0.55
            Accessible.role: canJump ? Accessible.Button : Accessible.StaticText
            Accessible.name: text
            Accessible.onPressAction: lyric.jump()

            function jump(): void {
                if (!lyric.canJump)
                    return;
                followDelay.stop();
                view.followPlayback = true;
                view.pendingCenterIndex = lyric.index;
                view.recenterAfterLayout();
                root.seekRequested(root.trackKey, Math.max(0, lyric.time) / (root.duration * 1000));
            }

            TapHandler {
                enabled: lyric.canJump
                acceptedButtons: Qt.LeftButton
                gesturePolicy: TapHandler.DragThreshold
                property var pressedTrack
                property real pressedTime
                onPressedChanged: if (pressed) {
                    pressedTrack = root.trackKey;
                    pressedTime = lyric.time;
                }
                onTapped: if (pressedTrack === root.trackKey && pressedTime === lyric.time)
                    lyric.jump()
            }
        }

        // Software rendering still shows clipped, readable lyrics.
        layer.enabled: visible && width > 0 && height > 0 && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            // Spread the threshold across the gradient instead of cutting at the edge.
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    Rectangle {
        id: fadeMask
        anchors.fill: parent
        visible: false
        layer.enabled: view.layer.enabled
        readonly property real edge: height > 0 ? Math.min(12 / height, 0.25) : 0
        gradient: Gradient {
            GradientStop {
                position: 0
                color: "transparent"
            }
            GradientStop {
                position: fadeMask.edge
                color: "white"
            }
            GradientStop {
                position: 1 - fadeMask.edge
                color: "white"
            }
            GradientStop {
                position: 1
                color: "transparent"
            }
        }
    }
}
