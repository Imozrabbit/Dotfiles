import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    readonly property var dnd: root.snapshot?.dnd ?? null
    readonly property var hasHistory: root.snapshot?.hasHistory ?? null
    readonly property int maxLineLength: 1024
    readonly property string requestPrefix: "bar-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2) + "-"
    property var snapshot: null
    property bool listening: false
    property string lineBuffer: ""
    property var pendingIds: []
    property int requestSequence: 0
    property int retryDelay: 2000

    function openPanel() {
        Quickshell.execDetached(["qs", "-c", "command-center", "ipc", "call", "command-center", "toggle"]);
    }

    function requestSnapshot() {
        if (snapshotRequest.running)
            return;
        const requestId = root.requestPrefix + (++root.requestSequence);
        // The echo can arrive before the request process exits.
        root.pendingIds.push(requestId);
        snapshotRequest.command = ["qs", "-c", "command-center", "ipc", "call", "notifications", "requestNotificationState", requestId];
        snapshotRequest.running = true;
    }

    function applyLine(line) {
        let next;
        try {
            next = JSON.parse(line);
        } catch (_) {
            return false;
        }
        if (!next || typeof next !== "object" || Object.keys(next).length !== 3
            || typeof next.dnd !== "boolean" || typeof next.hasHistory !== "boolean"
            || (next.requestId !== null && (typeof next.requestId !== "string"
                || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(next.requestId))))
            return false;

        if (root.snapshot === null) {
            if (!root.pendingIds.includes(next.requestId))
                return true;
            handshake.stop();
            snapshotRequest.running = false;
            root.pendingIds = [];
            root.retryDelay = 2000;
        }
        root.snapshot = next;
        return true;
    }

    function readOutput(chunk) {
        if (!root.listening || !subscription.running)
            return;
        const output = root.lineBuffer + chunk;
        let start = 0;
        for (let end = output.indexOf("\n"); end !== -1; end = output.indexOf("\n", start)) {
            if (end - start > root.maxLineLength || !root.applyLine(output.slice(start, end))) {
                root.disconnect();
                return;
            }
            start = end + 1;
        }
        if (output.length - start > root.maxLineLength)
            root.disconnect();
        else
            root.lineBuffer = output.slice(start);
    }

    function disconnect() {
        root.listening = false;
        root.snapshot = null;
        root.lineBuffer = "";
        root.pendingIds = [];
        handshake.stop();
        snapshotRequest.running = false;
        if (subscription.running) {
            subscription.running = false;
        } else {
            restartTimer.interval = root.retryDelay;
            root.retryDelay = Math.min(root.retryDelay * 2, 10000);
            restartTimer.restart();
        }
    }

    Process {
        id: subscription
        command: ["qs", "-c", "command-center", "ipc", "listen", "notifications", "notificationStateSnapshot"]
        running: true
        onStarted: {
            root.listening = true;
            handshake.ticks = 0;
            handshake.start();
        }
        onRunningChanged: {
            if (!subscription.running)
                root.disconnect();
        }
        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => root.readOutput(chunk)
        }
    }

    Process {
        id: snapshotRequest
    }

    Timer {
        id: handshake
        property int ticks: 0
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (handshake.ticks === 5) {
                root.disconnect();
                return;
            }
            handshake.ticks++;
            root.requestSnapshot();
        }
    }

    Timer {
        id: restartTimer
        onTriggered: subscription.running = true
    }
}
