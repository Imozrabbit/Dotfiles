pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../desktop" as Desktop

PanelWindow { // qmllint disable uncreatable-type
    id: root

    required property var players
    required property var settings
    required property ShellScreen targetScreen
    readonly property bool active: lockState.locked && root.targetScreen !== null

    screen: root.targetScreen
    visible: root.active && content.hasContent
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-command-center-lock-media"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    LockState {
        id: lockState
        enabled: root.targetScreen !== null
    }

    Desktop.LyricsFile {
        id: lyricsFile
        trackUrl: content.lyricTrackUrl
    }

    Content {
        id: content
        anchors.fill: parent
        active: root.active
        players: root.players
        settings: root.settings
        lines: lyricsFile.lines
    }
}
