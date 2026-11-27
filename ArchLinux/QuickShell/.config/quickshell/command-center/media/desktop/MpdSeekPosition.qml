pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    required property string trackUrl
    required property string trackId
    signal finished(real seconds, string state)

    function start(): void {
        if (!wire.path || !wire.songId || !wire.trackPath) {
            root.finished(-1, "");
            return;
        }
        deadline.start();
        wire.connected = true;
    }

    readonly property Timer timer: Timer {
        id: deadline
        interval: 250
        onTriggered: root.finished(-1, "")
    }

    readonly property Socket socket: Socket {
        id: wire
        path: {
            const host = Quickshell.env("MPD_HOST") ?? "";
            const runtime = Quickshell.env("XDG_RUNTIME_DIR") ?? "";
            if (host)
                return host.startsWith("/") && !host.includes("@") ? host : "";
            return runtime.startsWith("/") ? runtime + "/mpd/socket" : "";
        }
        // shortcut: Qt exposes MPRIS object paths as opaque variants; fall back if Qt changes their string representation.
        readonly property string songId: /(?:^|")\/org\/mpd\/Tracks\/(\d+)(?:$|")/.exec(root.trackId)?.[1] ?? ""
        readonly property string trackPath: {
            const uri = /^file:\/\/(?:localhost)?(\/[^?#]*)$/.exec(root.trackUrl);
            try {
                return uri ? decodeURIComponent(uri[1]) : "";
            } catch (_) {
                return "";
            }
        }
        property bool greeted: false
        property var fields: ({})

        onError: root.finished(-1, "")
        parser: SplitParser {
            onRead: line => {
                if (!wire.greeted) {
                    if (!/^OK MPD \d+\.\d+\.\d+$/.test(line)) {
                        root.finished(-1, "");
                        return;
                    }
                    wire.greeted = true;
                    wire.write("command_list_begin\nstatus\ncurrentsong\nconfig\ncommand_list_end\n");
                    wire.flush();
                } else if (line === "OK") {
                    const f = wire.fields;
                    const file = f.music_directory?.startsWith("/") && f.file ? f.music_directory.replace(/\/+$/, "") + "/" + f.file : "";
                    const matches = file === wire.trackPath && f.songid === wire.songId && f.Id === wire.songId;
                    const seconds = matches && /^\d+(\.\d+)?$/.test(f.elapsed) ? Number(f.elapsed) : -1;
                    root.finished(seconds, f.state ?? "");
                } else if (line.startsWith("ACK ")) {
                    root.finished(-1, "");
                } else {
                    const sep = line.indexOf(": ");
                    const key = line.slice(0, sep);
                    if (sep > 0 && ["elapsed", "state", "songid", "file", "Id", "music_directory"].includes(key))
                        wire.fields[key] = line.slice(sep + 2);
                }
            }
        }
    }
}
