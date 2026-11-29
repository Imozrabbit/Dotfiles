pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool enabled: false
    readonly property bool locked: root.enabled && watcher.confirmedLocked

    onEnabledChanged: if (!root.enabled)
        watcher.confirmedLocked = false

    Timer {
        id: retry
        interval: 5000
    }

    Process {
        id: watcher
        property bool confirmedLocked: false
        running: root.enabled && !retry.running
        command: ["python3", "-B", Quickshell.shellDir + "/media/lockscreen/watch-lock.py"]
        stdout: SplitParser {
            onRead: line => watcher.confirmedLocked = root.enabled && line === "locked"
        }
        onExited: {
            watcher.confirmedLocked = false;
            if (root.enabled)
                retry.restart();
        }
    }
}
