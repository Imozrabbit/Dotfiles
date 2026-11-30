// Mem.qml
pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // Read 0 to 1
    property real used01: 0.0

    Process {
        id: memProc
        command: ["awk", `$1 == "MemTotal:" { total = $2 }
             $1 == "MemAvailable:" { available = $2 }
             END {
                 if (total ~ /^[0-9]+$/ && available ~ /^[0-9]+$/ && total > 0 && available <= total)
                     printf "%.6f\\n", (total - available) / total
             }`, "/proc/meminfo"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const output = this.text.trim();
                if (output === "")
                    return;

                const value = Number(output);
                if (value >= 0 && value <= 1)
                    root.used01 = value;
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: memProc.running = true
    }
}
