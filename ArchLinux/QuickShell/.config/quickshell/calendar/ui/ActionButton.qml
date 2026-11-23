pragma ComponentBehavior: Bound
import QtQuick
import "../common/Theme.js" as Theme

Rectangle {
    id: root
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme
    opacity: enabled ? 1 : 0.4

    required property string label
    property bool primary: false
    property color accentColor: root.style.accent
    property bool destructive: false
    property int minimumWidth: 80
    signal clicked

    implicitWidth: Math.max(root.minimumWidth, buttonLabel.implicitWidth + 28)
    implicitHeight: 34
    radius: root.style.radius
    color: buttonMouse.pressed ? Qt.darker(root.primary ? root.accentColor : root.style.surfaceRaised, 1.2) : root.primary ? buttonHover.hovered ? Qt.lighter(root.accentColor, 1.12) : root.accentColor : buttonHover.hovered ? root.style.surfaceRaised : root.style.background
    border.width: root.primary ? 0 : 1
    border.color: root.destructive ? root.style.currentTime : root.style.border

    Text {
        id: buttonLabel
        anchors.centerIn: parent
        text: root.label
        textFormat: Text.PlainText
        color: root.primary ? root.style.background : root.destructive ? root.style.currentTime : root.style.text
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }

    HoverHandler {
        id: buttonHover
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
