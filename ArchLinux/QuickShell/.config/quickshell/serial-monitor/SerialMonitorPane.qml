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
    readonly property bool needsCsvChoice: session.log.recordingCsv || session.log.savingCsv || session.log.csvPending
    property bool closeAfterCsv: false
    property bool closingWindow: false
    signal csvCloseReady(bool wholeWindow)

    color: Theme.window
    Component.onCompleted: refreshPorts()
    // Switching tabs during an asynchronous scan or save abandons the close request.
    onVisibleChanged: if (!visible)
        closeAfterCsv = false

    function refreshPorts(): void {
        const previous = session.connectedPath || portPicker.currentValue;
        portPicker.model = session.scanPorts();
        const index = portPicker.indexOfValue(previous);
        portPicker.currentIndex = index >= 0 ? index : (portPicker.count > 0 ? 0 : -1);
    }

    function canClose(): bool {
        if (csvPicker.visible)
            return false;
        if (session.pendingWriteBytes === 0)
            return true;
        statusRow.waitingForSend = true;
        statusRow.dismissed = false;
        return false;
    }

    function requestCsvClose(wholeWindow: bool): void {
        closeAfterCsv = true;
        closingWindow = wholeWindow;
        if (session.log.recordingCsv) {
            if (!session.log.stopRecording(true))
                closeAfterCsv = false;
        } else if (session.log.csvPending && !session.log.savingCsv) {
            csvPicker.open();
        }
    }

    function finishCsvClose(): void {
        closeAfterCsv = false;
        Qt.callLater(csvCloseReady, closingWindow);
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

    function showSaved(message: string, path: string): void {
        const recovered = session.log.recoveredRows();
        const skipped = session.log.skippedRows();
        const rows = count => count + (count === 1 ? " row" : " rows");
        const details = [];
        if (recovered)
            details.push(rows(recovered) + " recovered");
        if (skipped)
            details.push(rows(skipped) + " skipped");
        logMessage = message + (details.length ? "(" + details.join(", ") + ") " : "") + path;
        messageTimer.restart();
    }

    CsvSignalPicker {
        id: csvPicker
        closing: receiver.closeAfterCsv
        inputPath: receiver.session.log.recordingPath + ".part"
        onKeepInput: {
            if (receiver.session.log.keepCsvInput()) {
                accepted = true;
                close();
                receiver.logMessage = "Closed without CSV export. Input path: " + inputPath;
                receiver.finishCsvClose();
            }
        }
        onSubmitted: selected => {
            const log = receiver.session.log;
            if (log.retryCsvScan() || log.exportCsv(selected)) {
                accepted = true;
                close();
            } else {
                error = receiver.session.log.errorString;
            }
        }
        onCanceled: {
            receiver.closeAfterCsv = false;
            if (fromRecording)
                receiver.logMessage = "Recording stopped. Select Export CSV to finish saving.";
            else
                receiver.session.log.cancelCsvSnapshot();
        }
    }

    Connections {
        target: receiver.session.log
        function onCsvStateChanged(): void {
            const log = receiver.session.log;
            messageTimer.stop();
            if (log.savingCsv) {
                if (!log.csvPending)
                    csvPicker.load([], true);
                receiver.logMessage = log.csvPending ? "Saving CSV…" : "Reading CSV signals…";
            } else {
                receiver.logMessage = "";
                if (log.csvPending && log.errorString) {
                    csvPicker.error = log.errorString;
                    if (receiver.closeAfterCsv && receiver.visible)
                        csvPicker.open();
                } else if (log.errorString) {
                    receiver.closeAfterCsv = false;
                }
            }
        }
        function onCsvReady(columns: list<var>, fromRecording: bool): void {
            csvPicker.load(columns, fromRecording);
            if (receiver.visible)
                csvPicker.open();
        }
        function onCsvSaved(path: string, fromRecording: bool): void {
            receiver.showSaved(fromRecording ? "Saved recording: " : "Saved log: ", path);
            if (fromRecording && receiver.closeAfterCsv)
                receiver.finishCsvClose();
        }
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
                enabled: !receiver.session.log.savingCsv
                csvAvailable: !receiver.session.log.csvPending
                compact: receiver.compact
                onTriggered: formatIndex => {
                    statusRow.dismissed = false;
                    const path = receiver.session.saveSnapshot(formatIndex, true);
                    if (path)
                        receiver.showSaved("Saved log: ", path);
                }
            }
            LogAction {
                recorder: true
                recording: receiver.session.log.recording
                pendingCsv: receiver.session.log.csvPending
                enabled: !receiver.session.log.savingCsv
                compact: receiver.compact
                onTriggered: formatIndex => {
                    statusRow.dismissed = false;
                    const log = receiver.session.log;
                    if (log.csvPending) {
                        if (!log.retryCsvScan())
                            csvPicker.open();
                    } else if (log.recording) {
                        if (log.stopRecording(true) && !log.savingCsv)
                            receiver.showSaved("Saved recording: ", log.recordingPath);
                    } else if (log.startRecording(formatIndex)) {
                        receiver.logMessage = "Recording: " + log.recordingPath;
                        messageTimer.restart();
                    }
                }
            }
        }
    }
}
