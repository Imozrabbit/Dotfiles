import Quickshell
import Quickshell.Io
import "Lyrics.js" as Lyrics

FileView {
    id: root

    property string trackUrl: ""
    readonly property string lyricsPath: Lyrics.pathFor(root.trackUrl, Quickshell.env("HOME"))
    property var lines: []

    path: root.lyricsPath
    printErrors: false
    // FileView keeps old data until the next read completes.
    onLyricsPathChanged: root.lines = []
    onLoaded: root.lines = Lyrics.parse(root.text())
    onLoadFailed: root.lines = []
}
