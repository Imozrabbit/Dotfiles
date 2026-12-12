import QtQuick
import Quickshell

ShellRoot {
    // Native plugins resolve relative to file URLs, not Quickshell's virtual qs: URLs.
    Loader {
        source: "file://" + Quickshell.shellPath("SerialMonitorWindow.qml")
        onStatusChanged: if (status === Loader.Error)
            Qt.callLater(() => Qt.exit(1))
    }
}
