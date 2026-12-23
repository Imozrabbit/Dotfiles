import QtQuick
import QtQuick.Layouts

Rectangle {
    id: group

    required property bool recorder
    property bool recording: false
    property bool pendingCsv: false
    property bool csvAvailable: true
    property bool compact: false
    signal triggered(int formatIndex)

    implicitHeight: 34
    implicitWidth: controls.implicitWidth + 2
    radius: 8
    color: recording ? "#321f28" : Theme.panel
    border.color: recording ? "#713744" : Theme.line

    RowLayout {
        id: controls
        anchors.centerIn: parent
        spacing: 0

        ActionButton {
            objectName: group.recorder ? "recordButton" : "saveLogButton"
            text: group.pendingCsv ? "Export CSV" : group.recording ? "Stop recording" : group.recorder ? "Record" : "Save log"
            enabled: format.currentIndex !== 2 || group.csvAvailable
            flat: true
            iconOnly: group.compact
            horizontalPadding: iconOnly ? 0 : 12
            implicitWidth: iconOnly ? 38 : implicitContentWidth + 2 * horizontalPadding
            glyph: !group.recorder || group.pendingCsv ? Theme.save : group.recording ? "M6 6h12v12H6z" : "M18 12a6 6 0 1 1-12 0a6 6 0 1 1 12 0"
            filled: group.recorder && !group.pendingCsv
            glyphColor: group.pendingCsv ? Theme.accent : group.recorder ? Theme.red : Theme.secondary
            ink: group.recording ? Theme.red : Theme.text
            hint: {
                if (group.pendingCsv)
                    return "Choose signals from the stopped recording";
                if (group.recording)
                    return format.currentIndex === 2 ? "Stop recording and choose CSV signals" : "Stop and save recording";
                if (format.currentIndex === 2)
                    return group.recorder ? "Record measurements and choose signals when stopped" : "Choose retained signals to save as CSV";
                if (group.recorder)
                    return format.currentIndex ? "Record raw bytes" : "Record UTF-8 text";
                return format.currentIndex ? "Save up to 64 KiB of the latest raw bytes" : "Save retained UTF-8 text, including filtered lines";
            }
            onClicked: group.triggered(format.currentIndex)
        }
        Rectangle {
            implicitWidth: 1
            implicitHeight: 16
            color: group.border.color
        }
        Picker {
            id: format
            objectName: group.recorder ? "recordFormat" : "snapshotFormat"
            Accessible.name: group.recorder ? "Recording format" : "Save log format"
            compact: true
            menuWidth: 164
            implicitWidth: group.recording ? 45 : 62
            rightPadding: group.recording ? 8 : 26
            font.family: Theme.mono
            font.pixelSize: 12
            model: ["UTF-8 text (.txt)", "Raw bytes (.bin)", "Measurements (.csv)"]
            currentIndex: group.recorder ? 1 : 0
            displayText: ["TXT", "BIN", "CSV"][currentIndex] ?? ""
            enabled: !group.recording && !group.pendingCsv
            hint: Accessible.name + ": " + currentText
        }
    }
}
