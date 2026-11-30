pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import Qt.labs.folderlistmodel
import "../common/Theme.js" as Theme

ListView {
    id: root
    property QtObject appearance: null
    readonly property var style: root.appearance || Theme
    property string folder: "/"
    signal fileSelected(string path, string name)

    clip: true
    activeFocusOnTab: true
    keyNavigationEnabled: true
    header: root.folder === "/" ? null : parentEntry
    model: FolderListModel {
        // Match the Calendar manager's local picker URL handling.
        folder: root.visible ? "file:////proc/self/root" + root.folder.split("/").map(encodeURIComponent).join("/") : ""
        showHidden: true
        showDirsFirst: true
        nameFilters: ["*.[zZ][iI][pP]"]
        sortField: FolderListModel.Name
    }

    function openFolder(path) {
        root.folder = path;
        root.currentIndex = 0;
        root.positionViewAtBeginning();
        root.forceActiveFocus();
    }

    delegate: FolderRow {
        required property string filePath
        onClicked: {
            const path = filePath.replace(/^\/+proc\/self\/root(?=\/|$)/, "").replace(/^\/+/, "/") || "/";
            if (fileIsDir)
                root.openFolder(path);
            else
                root.fileSelected(path, fileName);
        }
    }

    Component {
        id: parentEntry
        FolderRow {
            id: parentRow
            fileName: ".."
            fileIsDir: true
            focusPolicy: Qt.TabFocus
            highlighted: activeFocus
            Accessible.name: "Parent directory"
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onDownPressed: if (root.count > 0) {
                parentRow.focus = false;
                root.forceActiveFocus(Qt.TabFocusReason);
            }
            onClicked: {
                parentRow.focus = false;
                root.openFolder(root.folder.slice(0, root.folder.lastIndexOf("/")) || "/");
            }
        }
    }

    Keys.onUpPressed: event => {
        if (root.currentIndex > 0 || !root.headerItem) {
            event.accepted = false;
            return;
        }
        root.positionViewAtBeginning();
        root.headerItem.forceActiveFocus(Qt.TabFocusReason);
    }
    Keys.onReturnPressed: (currentItem as FolderRow)?.clicked()
    Keys.onEnterPressed: (currentItem as FolderRow)?.clicked()
    Controls.ScrollBar.vertical: Controls.ScrollBar {}

    component FolderRow: Controls.ItemDelegate {
        id: row
        required property string fileName
        required property bool fileIsDir
        width: root.width
        height: 28
        leftPadding: 9
        rightPadding: 9
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        highlighted: root.activeFocus && !(root.headerItem?.activeFocus) && ListView.isCurrentItem
        Accessible.name: fileName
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
}
