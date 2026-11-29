pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../common/Theme.js" as Theme

PanelWindow { // qmllint disable uncreatable-type
    id: root

    required property Controller controller
    property var themeColors: Theme.colors
    property var backgroundOpacity: null
    property var backgroundBrightnessLimit: null
    property var volumeTintStrength: null
    property var fontSizes: null
    property var titleFont: null
    property var artistFont: null
    property var lyricsFont: null
    property var highlightedLyricsFont: null
    property var highlightedLyricsTintStrength: null
    property var lyricsLineSpacing: null
    property var lyricsFollowDelayMs: null
    property var turntableSecondsPerRotation: null
    property var turntableBaseTintStrength: null
    property string turntableDeckSvg: ""
    property var spectrumLevels: []
    property var cavaTintStrength: null
    readonly property real cardHeight: content.implicitHeight
    readonly property real lyricSpace: content.lyricSpace
    signal actionRequested(var player, string action)
    signal seekRequested(var player, var trackKey, real ratio, bool lyricCue)
    signal volumeRequested(var player, real ratio)

    visible: root.controller.visible
    screen: root.controller.screen
    anchors.top: true
    anchors.left: true
    anchors.right: true
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-command-center-media-copy"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: contentMask

    Region {
        id: contentMask
        item: content
    }

    LyricsFile {
        id: lyricsFile
        trackUrl: content.lyricsTrackUrl
    }

    Content {
        id: content
        x: root.controller.x
        y: root.controller.y
        width: root.controller.width
        height: root.controller.height
        compactWidth: root.controller.minimumWidth
        availableHeight: root.controller.screen?.height ?? 0
        active: root.controller.visible
        player: root.controller.player
        themeColors: root.themeColors
        backgroundOpacity: root.backgroundOpacity
        backgroundBrightnessLimit: root.backgroundBrightnessLimit
        volumeTintStrength: root.volumeTintStrength
        fontSizes: root.fontSizes
        titleFont: root.titleFont
        artistFont: root.artistFont
        lyricsFont: root.lyricsFont
        highlightedLyricsFont: root.highlightedLyricsFont
        highlightedLyricsTintStrength: root.highlightedLyricsTintStrength
        lyricsLineSpacing: root.lyricsLineSpacing
        lyricsFollowDelayMs: root.lyricsFollowDelayMs
        turntableSecondsPerRotation: root.turntableSecondsPerRotation
        turntableBaseTintStrength: root.turntableBaseTintStrength
        turntableDeckSvg: root.turntableDeckSvg
        spectrumLevels: root.spectrumLevels
        cavaTintStrength: root.cavaTintStrength
        lyricLines: lyricsFile.lines
        onMoveRequested: (x, y) => root.controller.moveTo(x, y)
        onResizeRequested: (width, height) => root.controller.resizeTo(width, height)
        onActionRequested: (player, action) => root.actionRequested(player, action)
        onSeekRequested: (player, trackKey, ratio, lyricCue) => root.seekRequested(player, trackKey, ratio, lyricCue)
        onVolumeRequested: (player, ratio) => root.volumeRequested(player, ratio)
        onRemoveRequested: root.controller.remove()
    }
}
