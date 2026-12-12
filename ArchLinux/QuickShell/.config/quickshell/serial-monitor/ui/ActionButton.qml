import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control

    property string glyph: ""
    property string hint: ""
    property int iconSize: 18
    property bool iconOnly: text === ""
    property color glyphColor: ink
    property bool filled: false
    property color ink: highlighted ? Theme.canvas : checked ? Theme.accent : hovered || !flat ? Theme.text : Theme.secondary

    Accessible.name: text || hint
    hoverEnabled: true
    padding: 0
    horizontalPadding: iconOnly ? 0 : 14
    implicitHeight: flat ? 32 : 38
    implicitWidth: iconOnly ? implicitHeight : implicitContentWidth + 2 * horizontalPadding
    opacity: enabled ? 1 : 0.5
    font.family: Theme.sans
    font.pixelSize: 13
    font.weight: Font.DemiBold
    contentItem: Item {
        implicitWidth: label.implicitWidth
        Row {
            id: label
            anchors.centerIn: parent
            spacing: 8

            Glyph {
                visible: path !== ""
                anchors.verticalCenter: parent.verticalCenter
                path: control.glyph
                tint: control.glyphColor
                filled: control.filled
                size: control.iconSize
            }
            Text {
                visible: !control.iconOnly
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                font: control.font
                color: control.ink
            }
        }
    }
    background: Rectangle {
        radius: 7
        color: control.highlighted ? (control.hovered ? "#83e4ef" : Theme.accent) : control.down ? Theme.line : control.checked ? Theme.accentBg : control.hovered ? Theme.hover : control.flat ? "transparent" : Theme.control
        border.color: control.visualFocus ? Theme.accent : control.flat || control.highlighted ? "transparent" : Theme.line
        Behavior on color {
            ColorAnimation {
                duration: 90
            }
        }
    }
    Hint {
        visible: control.hovered && !control.down && text !== ""
        text: control.hint
    }
}
