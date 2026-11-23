pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel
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
    property string folder: "/"

    anchors.centerIn: parent
    width: Math.min(importer.phase === "review" ? 740 : 490, Math.max(0, parent.width - 24))
    height: Math.min(importer.phase === "review" ? 650 : 450, Math.max(0, parent.height - 24))
    modal: true
    focus: true
    padding: 12
    closePolicy: importer.busy ? Controls.Popup.NoAutoClose : Controls.Popup.CloseOnEscape
    Controls.Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.4)
    }
    onAboutToShow: {
        root.folder = (Quickshell.env("HOME") || "/").replace(/\/+$/, "") || "/";
        root.browsing = false;
    }
    onClosed: root.importer.reset()

    function inspectPath(path) {
        root.browsing = false;
        root.importer.inspect("file://" + path.split("/").map(encodeURIComponent).join("/"));
    }

    background: Rectangle {
        color: root.style.surface
        radius: root.style.radius
        border.color: root.style.border
    }

    component Button: ActionButton {
        minimumWidth: 0
        activeFocusOnTab: enabled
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
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            visible: root.importer.phase !== "review"

            Line {
                text: root.browsing ? "Choose calendar ZIP" : "Import calendars"
                font.pixelSize: 19
                font.weight: Font.DemiBold
            }
            RowLayout {
                visible: !root.browsing && !root.importer.restoring && root.importer.phase !== "result"
                Controls.TextField {
                    id: pathInput
                    objectName: "calendarZipImportPath"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    placeholderText: "/path/to/backup.zip"
                    color: root.style.text
                    Accessible.name: "Local ZIP path"
                    enabled: !root.importer.busy
                    onAccepted: if (text.startsWith("/"))
                        root.inspectPath(text)
                }
                Button {
                    appearance: root.appearance
                    label: "Browse…"
                    enabled: !root.importer.busy
                    onClicked: {
                        root.browsing = true;
                        files.forceActiveFocus();
                    }
                }
                Button {
                    appearance: root.appearance
                    label: "Preview"
                    enabled: !root.importer.busy && pathInput.text.startsWith("/")
                    onClicked: root.inspectPath(pathInput.text)
                }
            }
            RowLayout {
                visible: root.browsing
                Button {
                    appearance: root.appearance
                    label: "Up"
                    enabled: root.folder !== "/"
                    onClicked: root.folder = root.folder.slice(0, root.folder.lastIndexOf("/")) || "/"
                }
                Line {
                    text: root.folder
                    wrapMode: Text.NoWrap
                    elide: Text.ElideMiddle
                }
            }
            ListView {
                id: files
                objectName: "calendarZipImportFiles"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                visible: root.browsing
                keyNavigationEnabled: true
                activeFocusOnTab: visible
                model: FolderListModel {
                    folder: root.browsing ? "file:////proc/self/root" + root.folder.split("/").map(encodeURIComponent).join("/") : ""
                    showHidden: true
                    showDirsFirst: true
                    nameFilters: ["*.[zZ][iI][pP]"]
                }
                delegate: Controls.ItemDelegate {
                    id: entry
                    required property string filePath
                    required property string fileName
                    required property bool fileIsDir
                    width: files.width
                    highlighted: ListView.isCurrentItem && files.activeFocus
                    Accessible.name: fileName
                    contentItem: Text {
                        text: entry.fileIsDir ? entry.fileName + "/" : entry.fileName
                        textFormat: Text.PlainText
                        color: root.style.text
                        elide: Text.ElideMiddle
                    }
                    onClicked: {
                        const path = filePath.replace(/^\/+proc\/self\/root(?=\/|$)/, "").replace(/^\/+/, "/") || "/";
                        if (fileIsDir)
                            root.folder = path;
                        else {
                            pathInput.text = path;
                            root.inspectPath(path);
                        }
                    }
                }
                Keys.onReturnPressed: if (currentItem)
                    (currentItem as Controls.ItemDelegate).clicked()
                Keys.onEnterPressed: if (currentItem)
                    (currentItem as Controls.ItemDelegate).clicked()
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
            }

            Controls.ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                contentHeight: rows.implicitHeight
                visible: !root.browsing
                clip: true

                ColumnLayout {
                    id: rows
                    width: scroll.availableWidth
                    spacing: 10
                    Line {
                        objectName: "calendarZipImportStatus"
                        visible: text !== ""
                        text: root.importer.message || (root.importer.phase === "inspecting" ? "Checking ZIP…" : root.importer.restoring ? "Importing calendars…" : root.importer.phase === "result" ? "Imported " + root.importer.results.filter(item => item.outcome === "imported").length + " · Skipped " + root.importer.results.filter(item => item.outcome === "skipped").length : "")
                        color: root.importer.message ? root.style.warning : root.style.text
                    }
                    Line {
                        visible: root.importer.phase === "idle" || root.importer.phase === "preview"
                        text: "Only import trusted backups. ZIPs are unencrypted and may contain passwords. Reconnecting can upload backup events."
                        color: root.style.textMuted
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
                                    appearance: root.appearance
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
                                    appearance: root.appearance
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
                                visible: option.selection?.action === "rename"
                                text: option.modelData.id.slice(0, 123) + "-copy"
                                placeholderText: "New calendar ID"
                                Accessible.name: "New ID for " + option.modelData.name
                                color: root.style.text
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
                Item {
                    Layout.fillWidth: true
                }
                Button {
                    appearance: root.appearance
                    objectName: "calendarZipImportConfirm"
                    label: "Import and sync"
                    primary: true
                    visible: !root.browsing && root.importer.phase === "preview"
                    enabled: root.importer.readyToRestore
                    onClicked: root.importer.restore()
                }
                Button {
                    appearance: root.appearance
                    label: root.browsing ? "Back" : "Close"
                    enabled: !root.importer.busy
                    onClicked: {
                        if (root.browsing)
                            root.browsing = false;
                        else
                            root.close();
                    }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: root.importer.phase === "review"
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
