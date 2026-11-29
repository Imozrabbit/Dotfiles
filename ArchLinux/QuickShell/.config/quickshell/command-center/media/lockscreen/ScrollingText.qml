pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root

    property alias text: label.text
    property alias font: label.font
    property alias color: label.color
    property bool active: false
    property int trackKey: -1
    readonly property real overflow: Math.max(0, implicitWidth - width)

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    clip: true

    function resetScroll(): void {
        scroll.stop();
        label.x = 0;
        if (root.active && root.overflow > 0)
            scroll.start();
    }

    onActiveChanged: root.resetScroll()
    onOverflowChanged: root.resetScroll()
    onTextChanged: root.resetScroll()
    onTrackKeyChanged: root.resetScroll()

    Text {
        id: label
        objectName: "lockScrollingText"
        textFormat: Text.PlainText
    }

    SequentialAnimation {
        id: scroll

        PauseAnimation {
            duration: 5000
        }
        SequentialAnimation {
            loops: Animation.Infinite
            NumberAnimation {
                target: label
                property: "x"
                from: 0
                to: -root.overflow
                duration: Math.ceil(root.overflow * 40)
            }
            PauseAnimation {
                duration: 2000
            }
            PropertyAction {
                target: label
                property: "x"
                value: 0
            }
            PauseAnimation {
                duration: 10000
            }
        }
    }
}
