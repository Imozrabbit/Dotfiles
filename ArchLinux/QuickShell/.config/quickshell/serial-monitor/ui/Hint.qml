import QtQuick
import QtQuick.Controls.Basic

ToolTip {
    id: hint

    delay: 450
    padding: 8
    margins: 8
    contentItem: Text {
        text: hint.text
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: Theme.sans
        font.pixelSize: 12
        color: Theme.text
    }
    background: Rectangle {
        color: Theme.control
        border.color: Theme.line
        radius: 6
    }
}
