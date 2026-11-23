pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import "../common/Theme.js" as Theme

Controls.Popup {
    id: root
    objectName: "calendarExportDialog"

    required property var exporter
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme
    property bool browsing: false
    property string folder: "/"
    readonly property string zipName: {
        const name = filename.text;
        if (!name.trim() || name === "." || name === ".." || /[\/\x00-\x1f\x7f]/.test(name))
            return "";
        return /\.zip$/i.test(name) ? name : name + ".zip";
    }

    anchors.centerIn: parent
    width: Math.min(460, Math.max(0, parent.width - 24))
    height: Math.min(root.browsing ? 440 : root.exporter.result ? 300 : header.implicitHeight + body.implicitHeight + actions.implicitHeight + 2 * (padding + dialogLayout.spacing), Math.max(0, parent.height - 24))
    padding: root.browsing || width < 260 ? 12 : 16
    modal: true
    focus: true
    closePolicy: root.exporter.busy || root.browsing ? Controls.Popup.NoAutoClose : Controls.Popup.CloseOnEscape
    Controls.Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.4)
    }

    onAboutToShow: {
        root.exporter.reset();
        root.browsing = false;
        root.folder = (Quickshell.env("HOME") || "/").replace(/\/+$/, "") || "/";
        filename.clear();
        refresh.checked = false;
    }
    onOpened: chooseButton.forceActiveFocus()

    function directory(path) {
        return path.replace(/^\/+proc\/self\/root(?=\/|$)/, "").replace(/^\/+/, "/") || "/";
    }

    function inspectDestination() {
        if (!root.zipName || root.exporter.busy)
            return;
        const folder = root.folder.replace(/\/+$/, "");
        const path = folder + "/" + root.zipName;
        root.backToForm();
        root.exporter.inspect("file://" + path.split("/").map(encodeURIComponent).join("/"));
    }

    function backToForm() {
        root.browsing = false;
        chooseButton.forceActiveFocus();
    }

    function report(result) {
        if (!result)
            return "";
        const lines = result.ok ? [] : [result.message];
        if (result.warning)
            lines.push(result.warning);
        if (result.exported?.length)
            lines.push(result.exported.map(item => item.name).join("\n"));
        if (result.skipped?.length)
            lines.push("Skipped (" + result.skipped.length + "):\n" + result.skipped.map(item => item.name + " (" + item.id + "): " + item.reason).join("\n"));
        return lines.join("\n\n");
    }

    background: Rectangle {
        color: root.style.surface
        border.color: root.style.border
        radius: 13
    }

    component ExportButton: ActionButton {
        appearance: root.appearance
        activeFocusOnTab: true
        border.width: activeFocus || !primary ? 1 : 0
        border.color: activeFocus ? (primary ? root.style.background : root.style.text) : root.style.border
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    component FormText: Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        color: root.style.textMuted
        font.family: root.style.font
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    component FieldLabel: FormText {
        font.pixelSize: 9
        font.letterSpacing: 1.2
        font.weight: Font.DemiBold
    }

    component FolderEntry: Controls.ItemDelegate {
        id: row
        required property string fileName
        required property string filePath
        required property bool fileIsDir
        width: folders.width
        height: 28
        leftPadding: 9
        rightPadding: 9
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        highlighted: folders.activeFocus && ListView.isCurrentItem
        Accessible.name: fileName
        onClicked: {
            if (fileIsDir)
                root.folder = root.directory(filePath);
            else
                filename.text = fileName;
        }
        contentItem: Text {
            text: (row.fileIsDir ? "  " : "  ") + row.fileName
            textFormat: Text.PlainText
            color: root.style.text
            font.family: root.style.fontMono
            font.pixelSize: 12
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideMiddle
        }
        background: Rectangle {
            radius: root.style.radius
            color: row.down ? Qt.darker(root.style.surfaceRaised, 1.2) : row.hovered || row.highlighted ? root.style.surfaceRaised : "transparent"
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    contentItem: ColumnLayout {
        id: dialogLayout
        spacing: 10
        Keys.onEscapePressed: event => {
            event.accepted = root.browsing || root.exporter.busy;
            if (root.browsing)
                root.backToForm();
        }

        Rectangle {
            id: header
            Layout.fillWidth: true
            implicitHeight: 42
            radius: 13
            color: root.style.surfaceRaised
            Text {
                anchors.centerIn: parent
                text: root.browsing ? "Save ZIP as" : "Export calendars"
                color: root.style.text
                font.family: root.style.font
                font.pixelSize: 19
                font.weight: Font.DemiBold
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.browsing ? 1 : 0

            Flickable {
                id: scroll
                clip: true
                contentWidth: width
                contentHeight: body.height
                boundsBehavior: Flickable.StopAtBounds
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                ColumnLayout {
                    id: body
                    width: scroll.width
                    height: Math.max(scroll.height, implicitHeight)
                    spacing: root.width < 260 ? 8 : 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        spacing: 4

                        FieldLabel {
                            text: "ZIP DESTINATION"
                            Layout.topMargin: 4
                            Layout.bottomMargin: 4
                        }
                        Controls.Button {
                            id: chooseButton
                            objectName: "calendarExportChoose"
                            readonly property string destination: root.exporter.selection?.destination ?? root.exporter.result?.destination ?? ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: 34
                            leftPadding: 10
                            rightPadding: 10
                            hoverEnabled: true
                            enabled: !root.exporter.busy
                            text: destination || (root.exporter.busy ? root.exporter.operation === "inspect" ? "Checking destination…" : refresh.checked ? "Refreshing and exporting…" : "Exporting…" : "Choose destination…")
                            Accessible.name: destination ? "Change ZIP destination: " + destination : text
                            Keys.onReturnPressed: clicked()
                            Keys.onEnterPressed: clicked()
                            onClicked: {
                                root.browsing = true;
                                folders.forceActiveFocus();
                            }
                            contentItem: Text {
                                id: destinationText
                                text: chooseButton.text
                                textFormat: Text.PlainText
                                color: chooseButton.destination ? root.style.text : root.style.textMuted
                                font.family: root.style.font
                                font.pixelSize: 13
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideMiddle
                            }
                            background: Rectangle {
                                color: chooseButton.down ? Qt.darker(root.style.surfaceRaised, 1.2) : root.style.background
                                radius: root.style.radius
                                border.color: chooseButton.visualFocus ? root.style.accent : root.style.border
                            }
                            Controls.ToolTip {
                                visible: chooseButton.hovered && destinationText.truncated && !!chooseButton.destination
                                delay: 400
                                width: Math.min(root.availableWidth, implicitWidth)
                                contentItem: FormText {
                                    text: chooseButton.destination
                                    font.pixelSize: 11
                                    color: root.style.text
                                }
                                background: Rectangle {
                                    color: root.style.surfaceRaised
                                    radius: root.style.radius
                                    border.color: root.style.border
                                }
                            }
                        }
                    }
                    Controls.CheckBox {
                        id: refresh
                        objectName: "calendarExportRefresh"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        padding: 0
                        spacing: 8
                        enabled: !root.exporter.busy
                        text: "May upload local changes: refresh synced calendars"
                        indicator: Rectangle {
                            implicitWidth: 18
                            implicitHeight: implicitWidth
                            y: (refresh.height - height) / 2
                            radius: Math.min(4, root.style.radius)
                            color: refresh.checked ? root.style.accent : root.style.background
                            border.color: refresh.activeFocus ? root.style.accent : root.style.border
                            Text {
                                anchors.centerIn: parent
                                visible: refresh.checked
                                text: "✓"
                                color: root.style.background
                            }
                        }
                        contentItem: Text {
                            leftPadding: refresh.indicator.width + refresh.spacing
                            text: refresh.text
                            textFormat: Text.PlainText
                            color: refresh.enabled ? root.style.text : root.style.textMuted
                            font.family: root.style.font
                            font.pixelSize: 13
                            horizontalAlignment: Text.AlignLeft
                            verticalAlignment: Text.AlignVCenter
                            wrapMode: Text.Wrap
                        }
                    }
                    Item {
                        visible: !resultCard.visible
                        Layout.fillHeight: true
                        Layout.preferredHeight: 8
                    }
                    Rectangle {
                        id: resultCard
                        objectName: "calendarExportResultCard"
                        readonly property var result: root.exporter.result
                        visible: result !== null
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 28
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        color: root.style.surfaceRaised
                        border.color: root.style.border
                        radius: root.style.radius

                        Controls.ScrollView {
                            id: resultView
                            objectName: "calendarExportResultScroll"
                            anchors.fill: parent
                            anchors.margins: 5
                            clip: true
                            focusPolicy: Qt.TabFocus
                            contentWidth: availableWidth
                            contentHeight: resultBody.implicitHeight
                            onVisibleChanged: {
                                if (visible)
                                    (contentItem as Flickable).contentY = 0;
                            }

                            ColumnLayout {
                                id: resultBody
                                width: resultView.availableWidth
                                spacing: 4

                                FormText {
                                    objectName: "calendarExportResultTitle"
                                    readonly property int count: resultCard.result?.exported?.length ?? 0
                                    text: resultCard.result?.ok ? "ZIP saved · " + count + (count === 1 ? " calendar" : " calendars") : "Export failed"
                                    color: resultCard.result?.ok ? root.style.text : root.style.currentTime
                                    font.weight: Font.DemiBold
                                }
                                FormText {
                                    objectName: "calendarExportReport"
                                    text: root.report(resultCard.result)
                                    color: root.style.text
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                spacing: 6
                RowLayout {
                    ExportButton {
                        objectName: "calendarExportParent"
                        label: "Up"
                        enabled: root.folder !== "/"
                        onClicked: root.folder = root.folder.slice(0, root.folder.lastIndexOf("/")) || "/"
                    }
                    FormText {
                        text: root.folder
                        font.family: root.style.fontMono
                        font.pixelSize: 10
                        wrapMode: Text.NoWrap
                        elide: Text.ElideMiddle
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: root.style.radius
                    color: root.style.background
                    border.color: root.style.border
                    ListView {
                        id: folders
                        objectName: "calendarExportFolders"
                        anchors.fill: parent
                        anchors.margins: 4
                        clip: true
                        activeFocusOnTab: true
                        keyNavigationEnabled: true
                        delegate: FolderEntry {}
                        model: FolderListModel {
                            // Match the password picker: Qt reparses local folder paths as URLs.
                            folder: root.browsing ? "file:////proc/self/root" + root.folder.split("/").map(encodeURIComponent).join("/") : ""
                            showHidden: true
                            showDirsFirst: true
                            nameFilters: ["*.[zZ][iI][pP]"]
                            sortField: FolderListModel.Name
                        }
                        Keys.onReturnPressed: (currentItem as FolderEntry)?.clicked()
                        Keys.onEnterPressed: (currentItem as FolderEntry)?.clicked()
                        Controls.ScrollBar.vertical: Controls.ScrollBar {}
                    }
                }
                FieldLabel {
                    text: "ZIP FILENAME"
                }
                Controls.TextField {
                    id: filename
                    objectName: "calendarExportName"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    leftPadding: 10
                    rightPadding: 10
                    horizontalAlignment: TextInput.AlignHCenter
                    placeholderText: "calendar-export.zip"
                    Accessible.name: "ZIP filename"
                    color: root.style.text
                    placeholderTextColor: root.style.textMuted
                    selectionColor: root.style.accent
                    selectedTextColor: root.style.background
                    font.family: root.style.font
                    font.pixelSize: 13
                    background: Rectangle {
                        radius: root.style.radius
                        color: root.style.background
                        border.color: filename.activeFocus ? root.style.accent : root.style.border
                    }
                    onAccepted: root.inspectDestination()
                }
            }
        }

        RowLayout {
            id: actions
            ExportButton {
                objectName: root.browsing ? "calendarExportUse" : "calendarExportWrite"
                label: root.browsing ? "Use path" : root.exporter.selection?.exists ? "Replace ZIP" : "Export ZIP"
                primary: true
                enabled: !root.exporter.busy && (root.browsing ? !!root.zipName : root.exporter.selection !== null)
                onClicked: {
                    if (root.browsing)
                        root.inspectDestination();
                    else
                        root.exporter.write(refresh.checked, root.exporter.selection.exists);
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
            }
            ExportButton {
                objectName: root.browsing ? "calendarExportBack" : "calendarExportClose"
                label: root.browsing ? "Back" : "Close"
                minimumWidth: 0
                enabled: !root.exporter.busy
                onClicked: {
                    if (root.browsing)
                        root.backToForm();
                    else
                        root.close();
                }
            }
        }
    }
}
