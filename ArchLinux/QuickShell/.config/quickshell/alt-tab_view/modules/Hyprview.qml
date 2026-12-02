pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../layouts"
import "."
import "WorkspaceMiniMap.js" as WorkspaceMiniMap

PanelWindow {
    id: root

    // --- SETTINGS ---
    property bool liveCapture: false
    property bool moveCursorToActiveWindow: false

    // --- INTERNAL STATE ---
    property bool isActive: false
    property string selectedWindowKey: ""
    property var pendingActivation: null
    property var specialWorkspaces: new Map()
    property bool animateWindows: false
    property var lastPositions: ({})

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: isActive

    // LayerShell Configs
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.keyboardFocus: isActive ? 1 : 0
    WlrLayershell.namespace: "quickshell:expose"

    // --- IPC & EVENTS ---
    IpcHandler {
        target: "expose"
        function toggle() {
            root.toggleExpose();
        }

        function open() {
            if (!root.isActive)
                root.toggleExpose();
        }

        function close() {
            if (root.isActive)
                root.toggleExpose();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            switch (ev.name) {
            case "closelayer":
                if (!root.isActive && root.pendingActivation && ev.data === root.WlrLayershell.namespace)
                    root.focusPendingWindow();
                return;
            case "openwindow":
            case "closewindow":
            case "changefloatingmode":
            case "movewindow":
                if (root.isActive) {
                    Hyprland.refreshToplevels();
                    root.refreshThumbs();
                }
                return;
            case "activewindowv2":
            case "workspacev2":
            case "fullscreen":
                if (root.isActive)
                    Hyprland.refreshToplevels();
                return;
            case "activespecial": {
                const separator = ev.data.lastIndexOf(",");
                if (separator >= 0 && separator < ev.data.length - 1) {
                    const monitor = ev.data.slice(separator + 1);
                    // An empty name overrides an older snapshot after the workspace closes.
                    const name = ev.data.slice(0, separator);
                    root.specialWorkspaces = new Map(root.specialWorkspaces).set(monitor, name);
                    if (root.isActive)
                        Hyprland.refreshToplevels();
                }
                return;
            }
            case "monitorremoved":
                root.specialWorkspaces.delete(ev.data);
                Qt.callLater(root.refreshPreviewGeometry);
                return;
            case "monitoraddedv2":
                Qt.callLater(root.refreshPreviewGeometry);
                return;
            default:
                return;
            }
        }
    }

    Instantiator {
        active: root.isActive
        model: Quickshell.screens

        delegate: Connections {
            required property QtObject modelData
            target: modelData

            function onGeometryChanged() {
                Qt.callLater(root.refreshPreviewGeometry);
            }
        }
    }

    // Update thumbs every 125ms if liveCapture = false
    Timer {
        id: screencopyTimer
        interval: 125
        repeat: true
        running: !root.liveCapture && root.isActive
        onTriggered: root.refreshThumbs()
    }

    function toggleExpose() {
        if (root.isActive) {
            root.isActive = false;
            root.animateWindows = false;
            root.lastPositions = {};
            return;
        }

        root.pendingActivation = null;
        root.selectedWindowKey = "";
        exposeArea.searchText = "";
        searchBox.reset();
        root.isActive = true;
        root.refreshPreviewGeometry();
        Qt.callLater(root.refreshThumbs);
    }

    function requestWindowActivation(key, special, offScreen) {
        if (!root.isActive || !key)
            return;

        if (!special)
            root.dismissSpecialWorkspace();
        // Keep the target until Hyprland releases the picker's exclusive keyboard focus.
        root.pendingActivation = { key, offScreen };
        root.toggleExpose();
    }

    function focusPendingWindow() {
        const { key, offScreen } = root.pendingActivation;
        root.pendingActivation = null;

        const window = Hyprland.toplevels.values.find(toplevel => toplevel?.address === key);
        if (!window)
            return;

        const address = "address:0x" + key;
        const luaAddress = JSON.stringify(address);
        const usingLua = Hyprland.usingLua;
        Hyprland.dispatch(usingLua ? `hl.dsp.focus({ window = ${luaAddress} })` : "focuswindow " + address);

        // Raising simulates mouse motion, and the saved coordinates can still be off-screen.
        if (offScreen)
            return;
        Hyprland.dispatch(usingLua ? `hl.dsp.window.alter_zorder({ mode = "top", window = ${luaAddress} })` : "alterzorder top," + address);

        if (root.moveCursorToActiveWindow) {
            const info = window.lastIpcObject;
            const x = Math.round(info?.at?.[0] + info?.size?.[0] / 2);
            const y = Math.round(info?.at?.[1] + info?.size?.[1] / 2);
            if (Number.isFinite(x) && Number.isFinite(y)) {
                Hyprland.dispatch(usingLua ? `hl.dsp.cursor.move({ x = ${x}, y = ${y} })` : `movecursor ${x} ${y}`);
            }
        }
    }

    function refreshPreviewGeometry() {
        if (!root.isActive)
            return;
        Hyprland.refreshMonitors();
        Hyprland.refreshToplevels();
    }

    function refreshThumbs() {
        if (!root.isActive)
            return;
        for (var i = 0; i < winRepeater.count; ++i) {
            var it = winRepeater.itemAt(i);
            if (it && it.visible && it.refreshThumb) {
                it.refreshThumb();
            }
        }
    }

    function isSpecialWorkspace(workspace) {
        if (!workspace)
            return false;
        if (workspace.type)
            return workspace.type === "special";
        // Legacy Hyprland reserves -99 through -2 for special workspaces.
        if (Number.isInteger(workspace.id))
            return workspace.id >= -99 && workspace.id <= -2;
        var name = workspace.address || workspace.name || "";
        return name === "special" || name.startsWith("special:");
    }

    function dismissSpecialWorkspace() {
        const monitor = Hyprland.focusedMonitor;
        if (!monitor)
            return;

        const snapshot = monitor.lastIpcObject.specialWorkspace;
        const workspace = root.specialWorkspaces.get(monitor.name) ?? snapshot?.address ?? snapshot?.name ?? "";
        if (workspace !== "special" && !workspace.startsWith("special:"))
            return;

        const name = workspace.slice("special:".length);
        if (/[\x00-\x1f]/.test(name))
            return;
        if (Hyprland.usingLua)
            Hyprland.dispatch(`hl.dsp.workspace.toggle_special(${JSON.stringify(name)})`);
        else
            Hyprland.dispatch(name ? "togglespecialworkspace " + name : "togglespecialworkspace");
    }

    // --- USER INTERFACE ---
    FocusScope {
        id: mainScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (!root.isActive)
                return;
            if (event.key === Qt.Key_Escape) {
                root.toggleExpose();
                event.accepted = true;
                return;
            }

            const total = winRepeater.count;
            if (total <= 0)
                return;

            var selectedIndex = -1;
            if (root.selectedWindowKey) {
                for (var i = 0; i < total; ++i) {
                    var item = winRepeater.itemAt(i);
                    if (item && item.visible && item.winKey === root.selectedWindowKey) {
                        selectedIndex = i;
                        break;
                    }
                }
            }

            // Helper for horizontal navigation
            function moveSelectionHorizontal(delta) {
                const start = selectedIndex < 0 && delta < 0 ? 0 : selectedIndex;
                for (var step = 1; step <= total; ++step) {
                    var candidate = (start + delta * step + total) % total;
                    var it = winRepeater.itemAt(candidate);
                    if (it && it.visible) {
                        root.selectedWindowKey = it.winKey;
                        return;
                    }
                }
            }

            // Helper for vertical navigation
            function moveSelectionVertical(dir) {
                if (selectedIndex < 0) {
                    moveSelectionHorizontal(dir > 0 ? 1 : -1);
                    return;
                }

                var currentItem = winRepeater.itemAt(selectedIndex);
                var curCx = currentItem.x + currentItem.width / 2;
                var curCy = currentItem.y + currentItem.height / 2;

                var bestItem = null;
                var bestDy = Infinity;
                var bestDx = Infinity;
                const rowTolerance = 1;

                for (var i = 0; i < total; ++i) {
                    var it = winRepeater.itemAt(i);
                    if (!it || !it.visible || i === selectedIndex)
                        continue;
                    var cx = it.x + it.width / 2;
                    var cy = it.y + it.height / 2;
                    var dy = cy - curCy;

                    // Ignore subpixel differences between cards in the same row.
                    if (dy * dir < rowTolerance)
                        continue;
                    var absDy = Math.abs(dy);
                    var absDx = Math.abs(cx - curCx);

                    if (absDy <= bestDy - rowTolerance || (Math.abs(absDy - bestDy) < rowTolerance && absDx < bestDx)) {
                        bestDy = absDy;
                        bestDx = absDx;
                        bestItem = it;
                    }
                }

                if (bestItem) {
                    root.selectedWindowKey = bestItem.winKey;
                }
            }

            if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                moveSelectionHorizontal(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                moveSelectionHorizontal(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                moveSelectionVertical(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                moveSelectionVertical(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (selectedIndex >= 0) {
                    winRepeater.itemAt(selectedIndex).activateWindow();
                    event.accepted = true;
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            z: -1
            onClicked: root.toggleExpose()
        }

        Item {
            id: layoutContainer
            anchors.fill: parent
            anchors.margins: 32

            Column {
                id: layoutRoot
                anchors.fill: parent
                anchors.margins: 48
                spacing: 20

                // thumbs area
                Item {
                    id: exposeArea
                    width: layoutRoot.width
                    height: layoutRoot.height - searchBox.implicitHeight - layoutRoot.spacing

                    property string searchText: ""

                    ScriptModel {
                        id: windowLayoutModel
                        objectProp: "win"

                        property int areaW: exposeArea.width
                        property int areaH: exposeArea.height
                        property string query: exposeArea.searchText
                        property var rawToplevels: Hyprland.toplevels.values
                        readonly property var miniMaps: root.isActive
                            ? WorkspaceMiniMap.buildMaps(rawToplevels, Hyprland.monitors.values, root.specialWorkspaces) : null

                        onValuesChanged: {
                            const key = root.selectedWindowKey;
                            if (key && !values.some(item => item.win?.address === key))
                                root.selectedWindowKey = "";
                        }

                        values: {
                            // Bailout on wrong screen size & inactivity
                            if (!root.isActive)
                                return [];
                            if (areaW <= 0 || areaH <= 0)
                                return [];

                            var q = (query || "").toLowerCase();
                            var windowList = [];
                            var idx = 0;

                            if (!rawToplevels)
                                return [];

                            for (var it of rawToplevels) {
                                var w = it;
                                var clientInfo = w && w.lastIpcObject ? w.lastIpcObject : {};
                                var workspace = clientInfo && clientInfo.workspace ? clientInfo.workspace : null;
                                var workspaceId = workspace ? (workspace.id ?? (workspace.address || workspace.name)) : undefined;

                                // Hyprland 0.57 identifies special workspaces by address/name, without a numeric ID.
                                if (workspaceId === undefined || workspaceId === null || workspaceId === "")
                                    continue;
                                var size = clientInfo && clientInfo.size ? clientInfo.size : [0, 0];
                                if (!(size[0] > 0 && size[1] > 0))
                                    continue;

                                // Text filtering
                                var title = (w.title || clientInfo.title || "").toLowerCase();
                                var clazz = (clientInfo["class"] || "").toLowerCase();
                                var ic = (clientInfo.initialClass || "").toLowerCase();
                                var app = (w.appId || clientInfo.initialClass || "").toLowerCase();

                                if (q.length > 0) {
                                    var match = title.indexOf(q) !== -1 || clazz.indexOf(q) !== -1 || ic.indexOf(q) !== -1 || app.indexOf(q) !== -1;
                                    if (!match)
                                        continue;
                                }

                                windowList.push({
                                    win: w,
                                    workspaceId: workspaceId,
                                    isSpecialWorkspace: root.isSpecialWorkspace(workspace),
                                    width: size[0],
                                    height: size[1],
                                    originalIndex: idx++
                                });
                            }

                            // Keep special workspaces first, then sort by identity and originalIndex.
                            windowList.sort(function (a, b) {
                                if (a.isSpecialWorkspace !== b.isSpecialWorkspace)
                                    return a.isSpecialWorkspace ? -1 : 1;
                                if (typeof a.workspaceId !== typeof b.workspaceId)
                                    return typeof a.workspaceId === "number" ? -1 : 1;
                                if (a.workspaceId < b.workspaceId)
                                    return -1;
                                if (a.workspaceId > b.workspaceId)
                                    return 1;
                                if (a.originalIndex < b.originalIndex)
                                    return -1;
                                if (a.originalIndex > b.originalIndex)
                                    return 1;
                                return 0;
                            });

                            return SmartGridLayout.doLayout(windowList, areaW, areaH);
                        }
                    }

                    Repeater {
                        id: winRepeater
                        model: windowLayoutModel

                        delegate: WindowThumbnail {
                            required property var modelData
                            picker: root

                            hWin: modelData.win
                            thumbW: modelData.width
                            thumbH: modelData.height
                            miniMap: windowLayoutModel.miniMaps?.get(winKey) ?? null

                            // Layout-generated coordinates
                            targetX: modelData.x
                            targetY: modelData.y

                            hovered: visible && winKey !== "" && root.selectedWindowKey === winKey
                        }
                    }
                }

                SearchBox {
                    id: searchBox
                    onQueryEdited: function (text) {
                        root.animateWindows = true;
                        exposeArea.searchText = text;
                        root.selectedWindowKey = windowLayoutModel.values[0]?.win?.address ?? "";
                    }
                }
            }
        }
    }
}
