pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell.Wayland
import Quickshell.Hyprland
import Qt5Compat.GraphicalEffects

Item {
    id: thumbContainer

    required property var picker

    property var hWin: null
    readonly property var wHandle: hWin?.wayland ?? null
    readonly property string winKey: hWin?.address ?? ""

    property real thumbW: -1
    property real thumbH: -1
    property var miniMap: null

    readonly property var clientInfo: hWin?.lastIpcObject ?? ({})
    readonly property bool isSpecialWorkspace: picker?.isSpecialWorkspace(clientInfo.workspace) ?? false
    readonly property string workspaceLabel: {
        const workspace = clientInfo.workspace;
        if (!workspace)
            return "";
        if (isSpecialWorkspace) {
            const name = (workspace.name || workspace.address || "").replace(/^special:/, "");
            return !name || name === "special" ? "Special" : name;
        }
        if (Number.isInteger(workspace.id) && workspace.id > 0)
            return String(workspace.id);
        return workspace.name || (workspace.address || "").replace(/^name:/, "");
    }
    property bool hovered: false
    property bool closeRequested: false

    property real targetX: -1000
    property real targetY: -1000

    width: thumbW
    height: thumbH

    x: 0
    y: 0
    z: hovered ? 1 : 0

    visible: winKey !== ""

    NumberAnimation {
        id: animX
        target: thumbContainer
        property: "x"
        duration: 100
        easing.type: Easing.OutQuad
    }
    NumberAnimation {
        id: animY
        target: thumbContainer
        property: "y"
        duration: 100
        easing.type: Easing.OutQuad
    }
    function updateLastPos() {
        if (!picker?.isActive || !winKey)
            return;
        var lp = picker.lastPositions;
        var prev = lp[winKey] || ({});
        prev.x = x;
        prev.y = y;
        lp[winKey] = prev;
    }

    onTargetXChanged: {
        if (!picker?.animateWindows) {
            x = targetX;
            updateLastPos();
            return;
        }

        var lp = picker.lastPositions;
        var prev = lp[winKey];
        var startX = (prev && prev.x !== undefined) ? prev.x : targetX;

        if (startX === targetX) {
            x = targetX;
            updateLastPos();
            return;
        }

        animX.stop();
        animX.from = startX;
        animX.to = targetX;
        animX.start();
    }

    onTargetYChanged: {
        if (!picker?.animateWindows) {
            y = targetY;
            updateLastPos();
            return;
        }

        var lp = picker.lastPositions;
        var prev = lp[winKey];
        var startY = (prev && prev.y !== undefined) ? prev.y : targetY;

        if (startY === targetY) {
            y = targetY;
            updateLastPos();
            return;
        }

        animY.stop();
        animY.from = startY;
        animY.to = targetY;
        animY.start();
    }

    onXChanged: updateLastPos()
    onYChanged: updateLastPos()

    Component.onCompleted: {
        if (!picker.animateWindows) {
            x = targetX;
            y = targetY;
            updateLastPos();
        }
    }

    function activateWindow() {
        picker.requestWindowActivation(winKey, isSpecialWorkspace, !!miniMap);
    }

    function closeWindow() {
        if (!winKey)
            return;
        const address = "address:0x" + winKey;
        // Stop capture before dispatch, even if removing the window clears its mini-map first.
        closeRequested = true;
        Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.window.close({ window = ${JSON.stringify(address)} })` : "closewindow " + address);
    }

    function refreshThumb() {
        const preview = thumbLoader.preview;
        if (preview?.captureSource)
            preview.captureFrame();
    }

    Item {
        id: card
        anchors.fill: parent

        scale: thumbContainer.hovered ? 1.05 : 0.95
        transformOrigin: Item.Center

        Behavior on scale {
            NumberAnimation {
                duration: 100
                easing.type: Easing.OutQuad
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton

            onEntered: thumbContainer.picker.selectedWindowKey = thumbContainer.winKey
            onClicked: event => {
                thumbContainer.picker.selectedWindowKey = thumbContainer.winKey;

                if (event.button === Qt.LeftButton) {
                    thumbContainer.activateWindow();
                }
                if (event.button === Qt.MiddleButton) {
                    thumbContainer.closeWindow();
                }
            }
            onExited: {
                if (thumbContainer.picker.selectedWindowKey === thumbContainer.winKey) {
                    thumbContainer.picker.selectedWindowKey = "";
                }
            }
        }

        RectangularShadow {
            anchors.fill: parent
            radius: 16
            blur: 24
            spread: 10
            color: "#55000000"
            cached: true
        }

        Loader {
            id: thumbLoader
            readonly property ScreencopyView preview: item as ScreencopyView
            anchors.fill: parent
            active: !!thumbContainer.picker?.isActive && !!thumbContainer.wHandle && !thumbContainer.miniMap
            sourceComponent: ScreencopyView {
                id: thumb
                anchors.fill: parent
                captureSource: thumbContainer.closeRequested ? null : thumbContainer.wHandle
                live: thumbContainer.picker.liveCapture && thumbContainer.picker.isActive
                paintCursor: false
                visible: thumbContainer.picker.isActive && hasContent

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: thumb.width
                        height: thumb.height
                        radius: 16
                    }
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            color: {
                if (!thumbLoader.preview?.hasContent)
                    return "#B30B0A12";
                return thumbContainer.hovered ? "transparent" : "#33000000";
            }
            border.width: thumbContainer.hovered ? 3 : 2
            border.color: {
                if (thumbContainer.isSpecialWorkspace)
                    return thumbContainer.hovered ? "#c9f300d7" : "#4ff300d7";

                return thumbContainer.hovered ? "#ff0088cc" : "#cc444444";
            }
            radius: 16
        }

        Loader {
            x: 6
            y: 6
            width: Math.max(0, card.width - 12)
            height: Math.max(0, (badge.visible ? badge.y : card.height) - 12)
            active: !!thumbContainer.picker?.isActive && !thumbLoader.preview?.hasContent && width >= 18 && height >= 14
            sourceComponent: WindowPreviewPlaceholder {
                miniMap: thumbContainer.miniMap
                appId: thumbContainer.wHandle?.appId || thumbContainer.clientInfo["class"] || thumbContainer.clientInfo.initialClass || ""
            }
        }

        Rectangle {
            id: badge
            readonly property real padding: 7
            readonly property real gap: titleText.text ? 6 : 0
            readonly property real contentWidth: Math.max(0, width - 2 * padding)
            readonly property bool hasWorkspace: thumbContainer.workspaceLabel !== ""

            z: 100
            width: Math.min(titleText.implicitWidth + 2 * padding + (hasWorkspace ? workspaceChip.implicitWidth + gap : 0), card.width * 0.85)
            height: titleText.implicitHeight + 12
            visible: contentWidth >= 16 && y >= 0

            x: (card.width - width) / 2
            y: card.height - height - (card.height * 0.08)

            radius: 12
            color: thumbContainer.hovered ? "#E6141020" : "#B30B0A12"
            border.width: 2
            border.color: {
                if (thumbContainer.isSpecialWorkspace)
                    return thumbContainer.hovered ? "#c9f300d7" : "#4ff300d7";

                return thumbContainer.hovered ? "#ff0088cc" : "#cc444444";
            }

            Rectangle {
                id: workspaceChip
                anchors.left: parent.left
                anchors.leftMargin: badge.padding
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Math.max(height, workspaceText.implicitWidth + 12)
                width: Math.min(implicitWidth, badge.contentWidth - Math.min(titleText.implicitWidth + badge.gap, badge.contentWidth * 0.55))
                height: badge.height - 12
                visible: badge.hasWorkspace
                radius: 9
                color: thumbContainer.isSpecialWorkspace ? "#4d2e47" : "#343e50"

                Text {
                    id: workspaceText
                    anchors.fill: parent
                    anchors.leftMargin: Math.min(5, parent.width / 4)
                    anchors.rightMargin: anchors.leftMargin
                    text: thumbContainer.workspaceLabel
                    textFormat: Text.PlainText
                    color: "#eeedf3"
                    font.family: titleText.font.family
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Text {
                id: titleText
                x: badge.padding + (badge.hasWorkspace ? workspaceChip.width + badge.gap : 0)
                width: Math.max(0, badge.width - x - badge.padding)
                height: badge.height
                text: thumbContainer.hWin?.title || thumbContainer.clientInfo.title || ""
                textFormat: Text.PlainText
                color: "#e1e1e2"
                font.family: "Atkinson Hyperlegible Next"
                font.pixelSize: 15
                font.weight: thumbContainer.hovered ? Font.Bold : Font.Normal
                elide: Text.ElideRight
                horizontalAlignment: badge.hasWorkspace ? Text.AlignLeft : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
