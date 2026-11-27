pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: root

    required property var lines
    required property int lineIndex
    required property font lyricFont
    required property color lyricColor
    required property real lineSpacing

    onLineIndexChanged: Qt.callLater(view.followLine)
    onLyricFontChanged: view.recenterAfterLayout()

    ListView {
        id: view
        objectName: "mediaLyricsViewport"
        anchors.fill: parent
        model: root.lines
        currentIndex: root.lineIndex
        highlightFollowsCurrentItem: false
        interactive: false
        keyNavigationEnabled: false
        clip: true
        reuseItems: true
        spacing: root.lineSpacing
        // Keep the first and last lyrics eligible for centering.
        topMargin: height / 2
        bottomMargin: height / 2

        property int followedIndex: -1

        function recenterAfterLayout(): void {
            followedIndex = -1;
            Qt.callLater(followLine);
        }

        function followLine(): void {
            scroll.stop();
            if (count === 0)
                return;
            forceLayout();
            const index = Math.min(count - 1, Math.max(0, root.lineIndex));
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

        // Let resized or wrapped delegates finish layout before centering.
        onModelChanged: recenterAfterLayout()
        onWidthChanged: recenterAfterLayout()
        onHeightChanged: recenterAfterLayout()
        onSpacingChanged: recenterAfterLayout()
        Component.onCompleted: recenterAfterLayout()

        NumberAnimation {
            id: scroll
            target: view
            property: "contentY"
            duration: 250
            easing.type: Easing.OutCubic
        }

        delegate: Text {
            required property int index
            required property var modelData

            width: view.width
            text: modelData.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            font: root.lyricFont
            color: root.lyricColor
            opacity: index === root.lineIndex ? 1 : 0.55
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
