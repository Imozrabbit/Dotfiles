pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic

ComboBox {
    id: control

    property bool compact: false
    property string glyph: ""
    property string hint: ""
    property int menuWidth: width

    hoverEnabled: true
    implicitHeight: compact ? 32 : 38
    implicitWidth: 100
    leftPadding: glyph ? 40 : 10
    rightPadding: 30
    font.family: Theme.sans
    font.pixelSize: 13

    background: Rectangle {
        radius: 7
        color: control.hovered && control.enabled ? Theme.hover : control.compact ? "transparent" : Theme.control
        border.color: control.visualFocus && !control.down ? Theme.muted : control.compact ? "transparent" : Theme.line
        Glyph {
            visible: path !== ""
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            path: control.glyph
            tint: Theme.secondary
        }
    }
    contentItem: Text {
        text: control.displayText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        font: control.font
        color: control.enabled && !control.compact ? Theme.text : Theme.secondary
    }
    indicator: Glyph {
        x: control.width - width - 9
        anchors.verticalCenter: parent.verticalCenter
        size: 14
        path: Theme.chevron
        visible: control.enabled
        rotation: control.down ? 180 : 0
    }
    delegate: ItemDelegate {
        id: option
        required property int index
        width: ListView.view.width
        height: 34
        highlighted: control.highlightedIndex === index
        contentItem: Text {
            font.family: Theme.sans
            font.pixelSize: 13
            text: control.textAt(option.index)
            textFormat: Text.PlainText
            color: option.highlighted || control.currentIndex === option.index ? Theme.text : Theme.secondary
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 5
            color: option.highlighted || option.hovered ? Theme.hover : control.currentIndex === option.index ? Theme.control : "transparent"
        }
    }
    popup: Popup {
        x: control.compact ? control.width - width : 0
        y: control.compact ? control.height - height : 0
        width: control.menuWidth
        implicitHeight: Math.min(220, control.count * 34 + padding * 2)
        margins: 6
        padding: 5
        contentItem: ListView {
            clip: true
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            highlightMoveDuration: 0
            ScrollIndicator.vertical: ScrollIndicator {}
        }
        background: Rectangle {
            color: Theme.canvas
            border.color: Theme.line
            radius: 7
        }
    }
    Hint {
        visible: control.hovered && !control.down && text !== ""
        text: control.hint
    }
}
