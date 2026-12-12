import QtQuick
import QtQuick.Layouts
import "build/qml/SerialMonitor"
import "ui"

Rectangle {
    id: receiver

    readonly property SerialSession session: SerialSession {}
    readonly property bool inUse: session.connected || session.reconnecting
    readonly property string portName: (session.connectedPath || portPicker.currentValue || "").split("/").pop()
    readonly property string statusText: session.connected ? "Connected" : session.reconnecting ? "Reconnecting" : "Disconnected"
    readonly property bool compact: width < 570
    readonly property bool dense: height < 360
    readonly property int inset: dense ? 8 : compact ? 12 : 18
    property string logMessage: ""

    color: Theme.window
    Component.onCompleted: refreshPorts()

    function refreshPorts(): void {
        const previous = session.connectedPath || portPicker.currentValue;
        portPicker.model = session.scanPorts();
        const index = portPicker.indexOfValue(previous);
        portPicker.currentIndex = index >= 0 ? index : (portPicker.count > 0 ? 0 : -1);
    }

    function canClose(): bool {
        if (session.pendingWriteBytes === 0)
            return true;
        statusRow.waitingForSend = true;
        statusRow.dismissed = false;
        return false;
    }

    Connections {
        target: receiver.session
        function onPendingWriteBytesChanged(): void {
            if (receiver.session.pendingWriteBytes === 0)
                statusRow.waitingForSend = false;
        }
        function onConnectedChanged(): void {
            if (receiver.session.connected && receiver.session.connectedPath !== portPicker.currentValue)
                receiver.refreshPorts();
        }
    }

    Timer {
        id: messageTimer
        interval: 6000
        onTriggered: receiver.logMessage = ""
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: receiver.inset
        anchors.bottomMargin: receiver.dense ? 5 : 12
        spacing: receiver.dense ? 6 : 14

        RowLayout {
            Layout.fillWidth: true
            spacing: receiver.compact ? 6 : 10

            Picker {
                id: portPicker
                objectName: "portPicker"
                Accessible.name: "Serial port"
                Layout.fillWidth: true
                glyph: Theme.chip
                textRole: "label"
                valueRole: "path"
                enabled: !receiver.inUse && count > 0
                displayText: count ? currentText : "No ports found"
                hint: displayText
            }

            ActionButton {
                objectName: "refreshButton"
                glyph: Theme.refresh
                hint: "Refresh ports"
                flat: true
                enabled: !receiver.inUse
                onClicked: receiver.refreshPorts()
            }

            Picker {
                id: baudPicker
                Accessible.name: "Baud rate"
                implicitWidth: receiver.compact ? 110 : 156
                enabled: !receiver.inUse
                editable: true
                model: ["1200", "2400", "4800", "9600", "19200", "38400", "57600", "115200", "230400", "460800", "921600", "1000000", "2000000"]
                currentIndex: 3
                hint: "Baud rate · select or type a value"
                validator: RegularExpressionValidator {
                    regularExpression: /[1-9][0-9]{0,8}/
                }
                contentItem: Field {
                    id: baud
                    objectName: "baudRate"
                    Accessible.name: "Baud rate"
                    text: baudPicker.editText
                    font.family: Theme.mono
                    rightPadding: receiver.compact ? 0 : 36
                    validator: baudPicker.validator
                    inputMethodHints: Qt.ImhDigitsOnly
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !receiver.compact
                        text: "baud"
                        color: Theme.muted
                        font.family: Theme.sans
                        font.pixelSize: 12
                    }
                }
            }

            ActionButton {
                objectName: "connectButton"
                text: receiver.session.connected ? "Disconnect" : receiver.session.reconnecting ? "Cancel reconnect" : "Connect"
                glyph: receiver.inUse ? Theme.power : Theme.plug
                iconOnly: receiver.compact
                hint: iconOnly ? text : ""
                highlighted: !receiver.inUse && enabled
                enabled: receiver.inUse || (portPicker.currentIndex >= 0 && baud.acceptableInput)
                onClicked: {
                    statusRow.dismissed = false;
                    if (receiver.inUse)
                        receiver.session.closePort();
                    else
                        receiver.session.openPort(String(portPicker.currentValue), Number(baud.text), portPicker.model[portPicker.currentIndex]);
                }
            }
        }

        SerialConsole {
            Layout.fillWidth: true
            Layout.fillHeight: true
            session: receiver.session
            hasPorts: portPicker.count > 0
            dense: receiver.dense
            onSendFailed: statusRow.dismissed = false
        }

        RowLayout {
            id: statusRow
            Layout.fillWidth: true
            visible: message.text !== "" && !dismissed
            property bool dismissed: false
            property bool waitingForSend: false

            Field {
                id: message
                objectName: "monitorStatus"
                Layout.fillWidth: true
                implicitHeight: 24
                readOnly: true
                hoverEnabled: true
                font.pixelSize: 12
                color: receiver.session.log.errorString || receiver.session.errorString ? Theme.amber : Theme.secondary
                text: [statusRow.waitingForSend ? "Send in progress. Retry closing after it finishes, or disconnect to abort." : "", receiver.session.log.errorString || receiver.logMessage, receiver.session.errorString].filter(Boolean).join("  ·  ")
                onTextChanged: {
                    statusRow.dismissed = false;
                    cursorPosition = 0;
                }
                Hint {
                    visible: message.hovered && message.contentWidth > message.width
                    text: message.text
                }
            }
            ActionButton {
                objectName: "dismissStatus"
                flat: true
                implicitHeight: 24
                glyph: Theme.close
                hint: "Dismiss"
                onClicked: statusRow.dismissed = true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 9

            Rectangle {
                Layout.leftMargin: 4
                implicitWidth: 8
                implicitHeight: 8
                radius: 4
                color: receiver.session.reconnecting ? Theme.amber : receiver.session.connected ? Theme.green : Theme.muted
            }
            Text {
                text: receiver.statusText
                color: Theme.secondary
                font.family: Theme.sans
                font.pixelSize: 13
            }
            Glyph {
                id: history
                objectName: "historyNotice"
                readonly property bool textTrimmed: receiver.session.output.evictedCharacters > 0
                visible: textTrimmed || receiver.session.output.rawTruncated
                path: Theme.warning
                tint: Theme.amber
                size: 17
                Accessible.role: Accessible.StaticText
                Accessible.name: "Older " + (textTrimmed ? (receiver.session.output.rawTruncated ? "text and raw bytes" : "text") : "raw bytes") + " discarded. Save log includes retained data only."
                activeFocusOnTab: true
                HoverHandler {
                    id: historyHover
                }
                Hint {
                    visible: historyHover.hovered || history.activeFocus
                    text: history.Accessible.name
                }
            }
            Item {
                Layout.fillWidth: true
            }
            LogAction {
                recorder: false
                compact: receiver.compact
                onTriggered: binary => {
                    statusRow.dismissed = false;
                    const path = receiver.session.saveSnapshot(binary);
                    if (path) {
                        receiver.logMessage = "Saved log: " + path;
                        messageTimer.restart();
                    }
                }
            }
            LogAction {
                recorder: true
                recording: receiver.session.log.recording
                compact: receiver.compact
                onTriggered: binary => {
                    statusRow.dismissed = false;
                    const log = receiver.session.log;
                    const wasRecording = log.recording;
                    if (wasRecording ? log.stopRecording() : log.startRecording(binary)) {
                        receiver.logMessage = (wasRecording ? "Saved recording: " : "Recording: ") + log.recordingPath;
                        messageTimer.restart();
                    }
                }
            }
        }
    }
}
