import QtQuick
import QtQuick.Controls.Basic

TextField {
    id: field

    implicitHeight: 36
    padding: 0
    color: Theme.text
    placeholderTextColor: Theme.muted
    selectedTextColor: Theme.canvas
    selectionColor: Theme.accent
    font.family: Theme.sans
    font.pixelSize: 13
    verticalAlignment: TextInput.AlignVCenter
    selectByMouse: true
    background: null
}
