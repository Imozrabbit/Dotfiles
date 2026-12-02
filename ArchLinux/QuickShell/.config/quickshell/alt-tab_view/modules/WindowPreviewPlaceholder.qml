pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Item {
    id: placeholder

    required property var miniMap
    required property string appId
    readonly property bool showStatus: width >= 64 && height >= 42
    readonly property string status: {
        if (!miniMap?.direction)
            return "Preview unavailable";
        return ({left: "←", right: "→", up: "↑", down: "↓"})[miniMap.direction] + " Off-screen";
    }

    Accessible.role: Accessible.Graphic
    Accessible.name: status
    clip: true

    Column {
        id: content
        anchors.centerIn: parent
        width: parent.width
        spacing: 4

        Item {
            id: appIcon
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(42, parent.width, Math.max(0, placeholder.height
                - (tape.visible ? tape.height + content.spacing : 0)
                - (placeholder.showStatus ? caption.implicitHeight + content.spacing : 0)))
            height: width
            visible: width >= 12

            Image {
                id: icon
                anchors.fill: parent
                source: {
                    if (!appIcon.visible)
                        return "";
                    const appId = placeholder.appId;
                    const entryIcon = String(appId ? DesktopEntries.heuristicLookup(appId)?.icon || "" : "");
                    if (entryIcon.startsWith("/"))
                        return Qt.resolvedUrl(entryIcon);
                    const themeName = entryIcon || (/^[\w.+-]+$/.test(appId) ? appId : "");
                    return (themeName && Quickshell.iconPath(themeName, true)) || Quickshell.iconPath("application-x-executable", true);
                }
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
            }

            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.72
                height: parent.height * 0.54
                visible: icon.status !== Image.Ready
                radius: 3
                color: "transparent"
                border.color: "#8795ad"

                Rectangle {
                    x: 1
                    y: 3
                    width: parent.width - 2
                    height: 1
                    color: parent.border.color
                }
            }
        }

        Item {
            id: tape
            readonly property bool vertical: placeholder.miniMap?.direction === "up" || placeholder.miniMap?.direction === "down"
            readonly property real length: vertical ? Math.min(60, placeholder.height * 0.4) : Math.min(144, parent.width)
            readonly property real step: length / (placeholder.miniMap?.slotCount ?? 1)

            anchors.horizontalCenter: parent.horizontalCenter
            width: vertical ? 12 : length
            height: vertical ? length : 12
            visible: !!placeholder.miniMap

            Item {
                anchors.centerIn: parent
                width: tape.length
                height: 12
                rotation: tape.vertical ? 90 : 0

                Rectangle {
                    x: tape.step / 2
                    y: 5.5
                    width: parent.width - tape.step
                    height: 1
                    color: "#494e60"
                }

                Repeater {
                    model: placeholder.miniMap?.slotCount ?? 0
                    delegate: Rectangle {
                        id: mark

                        required property int index
                        readonly property bool viewport: mark.index === placeholder.miniMap?.viewportIndex
                        readonly property bool current: mark.index === placeholder.miniMap?.windowIndex

                        width: Math.min(mark.viewport ? 24 : mark.current ? 8 : 4, Math.max(1, tape.step - 1))
                        height: mark.viewport ? 10 : width
                        x: (mark.index + 0.5) * tape.step - width / 2
                        y: (parent.height - height) / 2
                        radius: mark.viewport ? 2 : width / 2
                        color: mark.viewport ? "#3c5369" : mark.current ? "#e1ecff" : "#788296"
                        border.width: mark.viewport ? 1 : 0
                        border.color: "#88a9c4"
                    }
                }
            }
        }

        Text {
            id: caption
            width: parent.width
            visible: placeholder.showStatus
            text: placeholder.status
            textFormat: Text.PlainText
            color: "#aeb9cc"
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }
}
