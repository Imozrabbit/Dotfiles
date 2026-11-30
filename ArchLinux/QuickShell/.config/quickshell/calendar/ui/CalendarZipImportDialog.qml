pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import "../common/Theme.js" as Theme

Controls.Popup {
    id: root
    objectName: "calendarZipImportDialog"

    required property var importer
    required property var conflictService
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme
    property bool browsing: false
    property alias folder: files.folder
    property string sourcePath: ""
    readonly property bool reviewing: root.importer.phase === "review"

    anchors.centerIn: parent
    width: Math.min(root.reviewing ? 740 : 460, Math.max(0, parent.width - 24))
    height: Math.min(root.reviewing ? 650 : root.browsing ? 440 : Math.min(440, header.implicitHeight + body.implicitHeight + actions.implicitHeight + 2 * (padding + form.spacing)), Math.max(0, parent.height - 24))
    modal: true
    focus: true
    padding: root.reviewing || root.browsing || width < 260 ? 12 : 16
    closePolicy: root.importer.busy || root.reviewing ? Controls.Popup.NoAutoClose : Controls.Popup.CloseOnReleaseOutside | (root.browsing ? Controls.Popup.NoAutoClose : Controls.Popup.CloseOnEscape)
    Controls.Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.4)
    }
    onAboutToShow: {
        root.folder = (Quickshell.env("HOME") || "/").replace(/\/+$/, "") || "/";
        root.browsing = false;
        root.sourcePath = "";
    }
    onOpened: if (chooseButton.visible && chooseButton.enabled)
        chooseButton.forceActiveFocus()
    onClosed: {
        root.browsing = false;
        root.importer.reset();
    }

    function backToForm() {
        root.browsing = false;
        chooseButton.forceActiveFocus();
    }

    function inspectPath(path) {
        root.sourcePath = path;
        root.backToForm();
        root.importer.inspect("file://" + path.split("/").map(encodeURIComponent).join("/"));
    }

    background: Rectangle {
        color: root.style.surface
        radius: 13
        border.color: root.style.border
    }

    component Button: ActionButton {
        appearance: root.appearance
        minimumWidth: 0
        activeFocusOnTab: enabled
        border.width: activeFocus || !primary ? 1 : 0
        border.color: activeFocus ? (primary ? root.style.background : root.style.text) : root.style.border
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    component Line: Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.style.text
        font.family: root.style.font
        font.pixelSize: 13
    }

    contentItem: Item {
        Keys.onEscapePressed: event => {
            event.accepted = root.browsing || root.importer.busy || root.reviewing;
            if (root.browsing && !root.importer.busy)
                root.backToForm();
        }

        ColumnLayout {
            id: form
            anchors.fill: parent
            spacing: 10
            visible: !root.reviewing

            Rectangle {
                id: header
                objectName: "calendarZipImportHeader"
                Layout.fillWidth: true
                implicitHeight: 42
                radius: 13
                color: root.style.surfaceRaised
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    text: root.browsing ? "Choose calendar ZIP" : "Import calendars"
                    color: root.style.text
                    font.family: root.style.font
                    font.pixelSize: root.width < 260 ? 16 : 19
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }

            Line {
                objectName: "calendarZipImportFolderPath"
                visible: root.browsing
                text: root.folder
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideMiddle
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.browsing
                radius: root.style.radius
                color: root.style.background
                border.color: root.style.border
                CalendarZipFileList {
                    id: files
                    objectName: "calendarZipImportFiles"
                    anchors.fill: parent
                    anchors.margins: 4
                    appearance: root.appearance
                    onFileSelected: path => root.inspectPath(path)
                }
            }

            Flickable {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: root.width < 260 ? 0 : 10
                Layout.rightMargin: Layout.leftMargin
                contentWidth: width
                contentHeight: body.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                visible: !root.browsing
                clip: true
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                onVisibleChanged: if (visible)
                    contentY = 0

                ColumnLayout {
                    id: body
                    width: scroll.width
                    height: implicitHeight
                    spacing: root.width < 260 ? 8 : 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: !root.importer.restoring && root.importer.phase !== "result"
                        spacing: 4
                        Line {
                            Layout.topMargin: 4
                            Layout.bottomMargin: 4
                            text: "ZIP FILE"
                            horizontalAlignment: Text.AlignHCenter
                            color: root.style.textMuted
                            font.pixelSize: 9
                            font.letterSpacing: 1.2
                            font.weight: Font.DemiBold
                        }
                        Controls.Button {
                            id: chooseButton
                            objectName: "calendarZipImportChoose"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: 34
                            leftPadding: 10
                            rightPadding: 10
                            hoverEnabled: true
                            enabled: !root.importer.busy
                            text: root.sourcePath || "Choose backup…"
                            Accessible.name: root.sourcePath ? "Change ZIP file: " + root.sourcePath : "Choose ZIP backup"
                            Keys.onReturnPressed: clicked()
                            Keys.onEnterPressed: clicked()
                            onClicked: {
                                root.browsing = true;
                                files.forceActiveFocus();
                            }
                            contentItem: Text {
                                text: chooseButton.text
                                textFormat: Text.PlainText
                                color: root.sourcePath ? root.style.text : root.style.textMuted
                                font.family: root.style.font
                                font.pixelSize: 13
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideMiddle
                            }
                            background: Rectangle {
                                radius: root.style.radius
                                color: chooseButton.down ? Qt.darker(root.style.surfaceRaised, 1.2) : root.style.background
                                border.color: chooseButton.visualFocus ? root.style.accent : root.style.border
                            }
                        }
                    }
                    Line {
                        objectName: "calendarZipImportWarning"
                        visible: root.importer.phase === "idle" || root.importer.phase === "preview"
                        text: "Only import trusted backups. ZIPs are unencrypted and may contain passwords. Reconnecting can upload backup events."
                        color: root.style.textMuted
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Line {
                        objectName: "calendarZipImportStatus"
                        visible: text !== ""
                        text: root.importer.message || (root.importer.phase === "inspecting" ? "Checking ZIP…" : root.importer.restoring ? "Importing calendars…" : root.importer.phase === "result" ? "Imported " + root.importer.results.filter(item => item.outcome === "imported").length + " · Skipped " + root.importer.results.filter(item => item.outcome === "skipped").length : "")
                        color: root.importer.message ? root.style.warning : root.style.text
                    }
                    Repeater {
                        model: root.importer.phase === "preview" ? root.importer.preview?.entries ?? [] : []
                        delegate: ColumnLayout {
                            id: option
                            Layout.fillWidth: true
                            required property var modelData
                            readonly property var selection: root.importer.decisions[modelData.id]
                            Line {
                                text: option.modelData.name + " (" + option.modelData.id + ")" + (option.modelData.origin ? " · " + option.modelData.origin : "")
                                font.weight: Font.DemiBold
                            }
                            Line {
                                visible: text !== ""
                                text: option.modelData.reason ?? ""
                                color: root.style.textMuted
                            }
                            Line {
                                visible: !!option.modelData.currentColor
                                text: visible ? "Current " + option.modelData.currentColor + " · Backup " + option.modelData.color : ""
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.preferredHeight: childrenRect.height
                                spacing: 5
                                visible: option.modelData.disposition === "id-conflict" || !!option.modelData.currentColor
                                Button {
                                    width: implicitWidth
                                    height: implicitHeight
                                    label: option.modelData.currentColor ? "Current color" : "Skip"
                                    primary: option.modelData.currentColor ? option.selection?.choice !== "imported" : option.selection?.action === "skip"
                                    onClicked: root.importer.setDecision(option.modelData.id, option.modelData.currentColor ? {
                                        action: "color",
                                        choice: "current"
                                    } : {
                                        action: "skip"
                                    })
                                }
                                Button {
                                    width: implicitWidth
                                    height: implicitHeight
                                    label: option.modelData.currentColor ? "Imported color" : "Rename"
                                    primary: option.modelData.currentColor ? option.selection?.choice === "imported" : option.selection?.action === "rename"
                                    onClicked: {
                                        if (option.modelData.currentColor)
                                            root.importer.setDecision(option.modelData.id, {
                                                action: "color",
                                                choice: "imported"
                                            });
                                        else {
                                            root.importer.setDecision(option.modelData.id, {
                                                action: "rename",
                                                newId: rename.text
                                            });
                                            rename.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                            Controls.TextField {
                                id: rename
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredHeight: 34
                                leftPadding: 10
                                rightPadding: 10
                                visible: option.selection?.action === "rename"
                                text: option.modelData.id.slice(0, 123) + "-copy"
                                placeholderText: "New calendar ID"
                                Accessible.name: "New ID for " + option.modelData.name
                                color: root.style.text
                                placeholderTextColor: root.style.textMuted
                                selectionColor: root.style.accent
                                selectedTextColor: root.style.background
                                font.family: root.style.font
                                font.pixelSize: 13
                                background: Rectangle {
                                    radius: root.style.radius
                                    color: root.style.background
                                    border.color: rename.activeFocus ? root.style.accent : root.style.border
                                }
                                onTextEdited: root.importer.setDecision(option.modelData.id, {
                                    action: "rename",
                                    newId: text
                                })
                            }
                        }
                    }
                    Repeater {
                        model: root.importer.phase === "preview" ? [] : root.importer.results
                        Line {
                            required property var modelData
                            text: (modelData.outcome === "imported" ? "Imported: " : modelData.outcome === "color-updated" ? "Color updated: " : modelData.outcome === "sync-uncertain" ? "Check server: " : "Skipped: ") + modelData.name + (modelData.reason ? " — " + modelData.reason : "") + (modelData.recoveryPaths?.length ? "\nRecovery: " + modelData.recoveryPaths.join(", ") : "")
                        }
                    }
                }
            }
            RowLayout {
                id: actions
                Button {
                    objectName: "calendarZipImportConfirm"
                    label: "Import and sync"
                    primary: true
                    visible: !root.browsing && root.importer.phase === "preview"
                    enabled: root.importer.readyToRestore
                    onClicked: root.importer.restore()
                }
                Item {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                }
                Button {
                    objectName: root.browsing ? "calendarZipImportBack" : "calendarZipImportClose"
                    label: root.browsing ? "Back" : "Close"
                    enabled: !root.importer.busy
                    onClicked: {
                        if (root.browsing)
                            root.backToForm();
                        else
                            root.close();
                    }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: root.reviewing
            sourceComponent: Component {
                ConflictResolutionPanel {
                    appearance: root.appearance
                    conflictService: root.conflictService
                    conversionService: root.importer
                    zipReview: true
                }
            }
        }
    }
}
