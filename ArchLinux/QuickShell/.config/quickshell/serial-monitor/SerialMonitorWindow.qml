pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import "ui"

FloatingWindow {
    id: window

    property int nextTabNumber: 2

    title: "Serial Monitor"
    implicitWidth: 860
    implicitHeight: 560
    minimumSize: Qt.size(440, 300)
    color: Theme.window
    onClosed: Qt.quit()

    function currentPane(): SerialMonitorPane {
        return (portTabs.currentItem as PortTab)?.pane ?? null;
    }

    Connections {
        target: window.contentItem.Window.window
        function onClosing(event: CloseEvent): void {
            // Keep the active picker in front and check every send before stopping a recording.
            let csvTab = -1;
            for (let offset = 0; offset < portTabs.count; ++offset) {
                const i = (portTabs.currentIndex + offset) % portTabs.count;
                const pane = (portTabs.itemAt(i) as PortTab).pane;
                if (!pane.canClose()) {
                    portTabs.setCurrentIndex(i);
                    event.accepted = false;
                    return;
                }
                if (csvTab < 0 && pane.needsCsvChoice)
                    csvTab = i;
            }
            if (csvTab >= 0) {
                window.requestCsvChoice(csvTab, true);
                event.accepted = false;
                return;
            }
            for (let i = 0; i < portTabs.count; ++i) {
                if (!window.finishTab(i)) {
                    portTabs.setCurrentIndex(i);
                    event.accepted = false;
                    return;
                }
            }
        }
    }

    function requestCsvChoice(index: int, wholeWindow: bool): bool {
        const pane = (portTabs.itemAt(index) as PortTab).pane;
        if (!pane.needsCsvChoice)
            return false;
        portTabs.setCurrentIndex(index);
        pane.requestCsvClose(wholeWindow);
        return true;
    }

    function finishTab(index: int): bool {
        const session = (portTabs.itemAt(index) as PortTab).pane.session;
        const wasRecording = session.log.recording;
        const sent = session.closePort();
        const saved = !wasRecording || (session.log.stopRecording() && session.log.errorString === "");
        return sent && saved;
    }

    function closeTab(index: int): void {
        if (tabModel.count <= 1 || index < 0)
            return;
        if (!(portTabs.itemAt(index) as PortTab).pane.canClose() || requestCsvChoice(index, false) || !finishTab(index)) {
            portTabs.setCurrentIndex(index);
            return;
        }

        // Select the next pane before removal, even when its new index will be unchanged.
        if (index === portTabs.currentIndex)
            portTabs.setCurrentIndex(index + 1 < tabModel.count ? index + 1 : index - 1);
        tabModel.remove(index);
    }

    ListModel {
        id: tabModel
        ListElement {
            tabNumber: 1
        }
    }

    component PortTab: TabButton {
        id: tab

        required property int tabNumber
        required property int index
        readonly property bool recording: pane.session.log.recording
        readonly property SerialMonitorPane pane: SerialMonitorPane {
            objectName: "portPane" + tab.tabNumber
            parent: pages
            anchors.fill: parent
            visible: tab.checked
            onCsvCloseReady: wholeWindow => {
                if (wholeWindow)
                    window.contentItem.Window.window.close();
                else
                    window.closeTab(tab.index);
            }
        }

        text: pane.portName || "Port " + tabNumber
        width: Math.max(126, Math.min(210, name.implicitWidth + (close.visible ? 78 : 54)))
        implicitHeight: portTabs.height
        padding: 0
        hoverEnabled: true
        Accessible.description: pane.statusText + (recording ? ", recording" : "")

        background: Rectangle {
            color: tab.checked ? Theme.window : tab.hovered ? Theme.panel : "transparent"
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 2
                color: tab.visualFocus || tab.checked ? Theme.accent : "transparent"
            }
        }
        contentItem: RowLayout {
            spacing: 9

            Rectangle {
                Layout.leftMargin: 16
                implicitWidth: 8
                implicitHeight: 8
                radius: 4
                color: tab.recording ? Theme.red : tab.pane.session.connected ? Theme.green : tab.pane.session.reconnecting ? Theme.amber : "transparent"
                border.color: tab.recording || tab.pane.inUse ? color : Theme.muted
            }
            Text {
                id: name
                Layout.fillWidth: true
                Layout.rightMargin: close.visible ? 0 : 16
                text: tab.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: tab.checked ? Theme.text : Theme.secondary
                font.family: Theme.mono
                font.pixelSize: 13
                font.weight: Font.Medium
            }
            ActionButton {
                id: close
                objectName: "closeTabButton"
                Layout.rightMargin: 7
                implicitHeight: 24
                flat: true
                visible: enabled
                enabled: tabModel.count > 1
                glyph: Theme.close
                iconSize: 15
                hint: "Close " + tab.text
                onClicked: window.closeTab(tab.index)
            }
        }
        Hint {
            visible: tab.hovered && !close.hovered
            text: tab.text + " · " + tab.Accessible.description
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: window.height < 390 ? 36 : 44
            color: Theme.canvas

            Rectangle {
                anchors.bottom: parent.bottom
                height: 1
                width: parent.width
                color: Theme.line
            }

            TabBar {
                id: portTabs
                objectName: "portTabs"
                background: null
                height: parent.height
                width: Math.min(contentWidth, parent.width - 48)
                spacing: 1
                clip: true

                Repeater {
                    model: tabModel
                    PortTab {}
                }
            }

            ActionButton {
                anchors.left: portTabs.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                objectName: "addTabButton"
                glyph: Theme.plus
                hint: "New port tab"
                flat: true
                onClicked: {
                    tabModel.append({
                        tabNumber: window.nextTabNumber
                    });
                    window.nextTabNumber += 1;
                    portTabs.setCurrentIndex(tabModel.count - 1);
                }
            }
        }

        Item {
            id: pages
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
