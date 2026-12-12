import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "build/qml/SerialMonitor"
import "ui"

Rectangle {
    id: panel

    required property SerialSession session
    required property bool hasPorts
    required property bool dense
    readonly property bool compact: width < 530
    property bool plotting: false
    readonly property bool reading: visible && !plotting
    signal sendFailed

    color: Theme.canvas
    radius: 11
    border.color: Theme.line
    onReadingChanged: {
        if (reading && receiveScroll)
            Qt.callLater(receiveScroll.updateText);
    }

    component Divider: Rectangle {
        implicitWidth: 1
        implicitHeight: 18
        color: Theme.line
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 1
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: panel.dense ? 38 : 48
            topLeftRadius: 10
            topRightRadius: 10
            color: Theme.panel

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: panel.compact ? 2 : 5

                ActionButton {
                    objectName: "monitorView"
                    text: "Monitor"
                    flat: true
                    horizontalPadding: panel.compact ? 6 : 11
                    checked: !panel.plotting
                    onClicked: panel.plotting = false
                }
                ActionButton {
                    objectName: "plotView"
                    text: "Plotter"
                    flat: true
                    horizontalPadding: panel.compact ? 6 : 11
                    checked: panel.plotting
                    onClicked: panel.plotting = true
                }
                Divider {
                    Layout.leftMargin: 3
                    Layout.rightMargin: 3
                }
                PlotScale {
                    visible: panel.plotting
                    Layout.fillWidth: true
                    graph: plotter.graph
                }
                ActionButton {
                    objectName: "plotPause"
                    visible: panel.plotting
                    flat: true
                    text: checked ? "Resume" : "Pause"
                    hint: text + " plot display"
                    iconOnly: panel.compact
                    horizontalPadding: panel.compact ? 0 : 9
                    checked: panel.session.plot.paused
                    glyph: checked ? Theme.play : Theme.pause
                    glyphColor: checked ? Theme.amber : ink
                    onClicked: panel.session.plot.paused = !panel.session.plot.paused
                }
                ActionButton {
                    objectName: "plotClear"
                    visible: panel.plotting
                    text: "Clear"
                    hint: "Clear plot history"
                    flat: true
                    iconOnly: panel.compact
                    horizontalPadding: panel.compact ? 0 : 9
                    glyph: Theme.clear
                    onClicked: panel.session.plot.clear()
                }

                Glyph {
                    visible: !panel.plotting && !panel.compact
                    path: Theme.search
                    tint: filter.activeFocus ? Theme.accent : Theme.muted
                }
                Field {
                    id: filter
                    visible: !panel.plotting
                    Layout.minimumWidth: 0
                    objectName: "outputFilter"
                    Accessible.name: "Filter output"
                    Layout.leftMargin: 4
                    Layout.fillWidth: true
                    placeholderText: "Filter output"
                    text: panel.session.output.filter
                    onTextEdited: panel.session.output.filter = text
                    Keys.onEscapePressed: panel.session.output.filter = ""
                }
                ActionButton {
                    hint: "Clear filter"
                    flat: true
                    glyph: Theme.close
                    visible: !panel.plotting && filter.length > 0
                    onClicked: panel.session.output.filter = ""
                }
                Divider {
                    visible: !panel.plotting
                    Layout.rightMargin: 5
                }
                ActionButton {
                    visible: !panel.plotting
                    objectName: "timestamps"
                    hint: "Timestamps"
                    glyph: Theme.clock
                    flat: true
                    checkable: true
                    checked: panel.session.output.showTimestamps
                    onToggled: panel.session.output.showTimestamps = checked
                }
                ActionButton {
                    id: autoScroll
                    visible: !panel.plotting
                    objectName: "autoScroll"
                    hint: "Auto-scroll"
                    glyph: Theme.follow
                    flat: true
                    checkable: true
                    checked: true
                    onToggled: {
                        if (checked)
                            receiveScroll.viewport.contentY = receiveScroll.bottomY;
                    }
                }
                ActionButton {
                    visible: !panel.plotting
                    objectName: "pauseButton"
                    hint: checked ? "Resume display" : "Pause display"
                    flat: true
                    glyph: checked ? Theme.play : Theme.pause
                    glyphColor: checked ? Theme.amber : ink
                    checked: panel.session.output.paused
                    onClicked: panel.session.output.paused = !panel.session.output.paused
                }
                ActionButton {
                    visible: !panel.plotting
                    objectName: "clearButton"
                    hint: "Clear history"
                    flat: true
                    glyph: Theme.clear
                    onClicked: panel.session.output.clear()
                }
            }
        }

        Divider {
            Layout.fillWidth: true
            implicitHeight: 1
        }

        SerialPlotter {
            id: plotter
            visible: panel.plotting
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            session: panel.session
        }

        ScrollView {
            id: receiveScroll
            visible: !panel.plotting
            objectName: "receiveScroll"

            readonly property Flickable viewport: contentItem as Flickable
            readonly property real bottomY: viewport ? viewport.originY + Math.max(0, viewport.contentHeight - viewport.height) : 0

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            contentWidth: availableWidth
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                id: scrollBar
                width: 9
                padding: 2
                background: null
                contentItem: Rectangle {
                    radius: 3
                    color: scrollBar.pressed || scrollBar.hovered ? Theme.muted : "#394450"
                }
            }

            function updateText(): void {
                if (!panel.reading || !viewport)
                    return;
                const previousY = viewport.contentY;
                receiveArea.text = panel.session.output.text;
                // Replacing TextArea text can scroll back to the reset cursor.
                viewport.contentY = autoScroll.checked ? bottomY : Math.max(viewport.originY, Math.min(previousY, bottomY));
            }

            Connections {
                target: panel.session.output
                enabled: panel.reading
                function onTextChanged(): void {
                    receiveScroll.updateText();
                }
            }

            TextArea {
                id: receiveArea
                objectName: "receiveArea"
                Accessible.name: "Received serial text"
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                font.family: Theme.mono
                font.pixelSize: panel.compact ? 12 : 14
                padding: panel.dense ? 10 : 16
                color: Theme.text
                selectedTextColor: Theme.canvas
                selectionColor: Theme.accent
                background: null
                placeholderTextColor: Theme.muted
                placeholderText: panel.session.output.filter ? "No matching output" : ""
            }
        }

        Divider {
            Layout.fillWidth: true
            implicitHeight: 1
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: panel.dense ? 42 : 56
            bottomLeftRadius: 10
            bottomRightRadius: 10
            color: Theme.panel

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 15
                anchors.rightMargin: 10
                spacing: 9
                enabled: panel.session.connected

                Glyph {
                    path: Theme.prompt
                    tint: panel.session.connected ? Theme.accent : Theme.muted
                }
                Field {
                    id: sendMessage
                    objectName: "sendMessage"
                    Accessible.name: "Message to send"
                    Layout.fillWidth: true
                    font.family: Theme.mono
                    placeholderText: "Send a message…"
                    // Keep oversize pastes over the native byte limit so Send rejects them.
                    maximumLength: 65537
                    onAccepted: sendButton.click()
                }
                Divider {}
                Picker {
                    id: lineEnding
                    objectName: "lineEnding"
                    Accessible.name: "Line ending"
                    compact: true
                    implicitWidth: panel.compact ? 78 : 110
                    hint: "Line ending"
                    textRole: "label"
                    valueRole: "ending"
                    displayText: !panel.compact && currentIndex === 0 ? "No ending" : currentText
                    model: [
                        {
                            label: "None",
                            ending: SerialSession.NoEnding
                        },
                        {
                            label: "LF",
                            ending: SerialSession.LF
                        },
                        {
                            label: "CR",
                            ending: SerialSession.CR
                        },
                        {
                            label: "CRLF",
                            ending: SerialSession.CRLF
                        }
                    ]
                }
                ActionButton {
                    id: sendButton
                    objectName: "sendButton"
                    text: "Send"
                    hint: "Send message · Enter"
                    glyph: Theme.send
                    iconOnly: panel.compact
                    implicitHeight: 32
                    highlighted: enabled
                    enabled: sendMessage.length > 0 || lineEnding.currentValue !== SerialSession.NoEnding
                    onClicked: {
                        if (panel.session.writeText(sendMessage.text, lineEnding.currentValue))
                            sendMessage.clear();
                        else
                            panel.sendFailed();
                    }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        visible: !panel.plotting && receiveArea.length === 0 && !panel.session.output.filter && receiveScroll.height >= 24
        spacing: 7

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: receiveScroll.height >= 145
            source: "ui/signal.svg"
            sourceSize: Qt.size(264, 96)
            width: 132
            height: 48
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: panel.session.output.paused ? "Display paused" : panel.session.connected ? "Waiting for data" : panel.session.reconnecting ? "Waiting for device" : panel.hasPorts ? "Ready to connect" : "No serial ports found"
            font.family: Theme.sans
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: receiveScroll.height >= 70
            text: panel.session.output.paused ? "Resume to see the latest output." : panel.session.connected ? "Incoming serial data will appear here." : panel.session.reconnecting ? "Reconnect the device to resume." : panel.hasPorts ? "Select a port and baud rate, then connect." : "Plug in a device and refresh the port list."
            font.family: Theme.sans
            font.pixelSize: 13
            color: Theme.muted
        }
    }
}
