pragma ComponentBehavior: Bound
import QtQuick
import ".." as Media
import "../../common/Config.js" as ConfigParser
import "../../common/Theme.js" as Theme

Item {
    id: root

    property var player: null
    property bool active: false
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
    property real compactWidth: width
    property real availableHeight: Infinity
    property int lyricsMode: Media.MediaCard.LyricsOff
    property var lyricLines: []
    readonly property var lyricsPlayer: root.active && card.showLyricsButton ? root.player : null
    readonly property string lyricsTrackUrl: root.lyricsPlayer?.trackUrl ?? ""
    readonly property real lyricSpace: card.lyricSpace
    property point dragOrigin: Qt.point(0, 0)
    signal moveRequested(real x, real y)
    signal resizeRequested(real width, real height)
    signal actionRequested(var player, string action)
    signal seekRequested(var player, var trackKey, real ratio, bool lyricCue)
    signal volumeRequested(var player, real ratio)
    signal removeRequested

    implicitWidth: 268
    implicitHeight: card.naturalHeight
    width: implicitWidth
    height: implicitHeight
    enabled: root.active

    onPlayerChanged: volume.pressedPlayer = null

    LyricClock {
        id: lyrics
        player: root.visible && root.lyricsMode !== Media.MediaCard.LyricsOff ? root.lyricsPlayer : null
        lines: root.lyricLines
    }

    Item {
        anchors.fill: parent
        DragHandler {
            id: drag
            target: null
            enabled: root.active && root.visible
            acceptedButtons: Qt.LeftButton
            // Never take a pointer already grabbed by playback buttons or the seekbar.
            grabPermissions: PointerHandler.ApprovesTakeOverByAnything
            cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onActiveChanged: if (active)
                root.dragOrigin = Qt.point(root.x, root.y)
            onActiveTranslationChanged: {
                if (active)
                    root.moveRequested(root.dragOrigin.x + activeTranslation.x, root.dragOrigin.y + activeTranslation.y);
            }
        }
    }

    Media.MediaCard {
        id: card
        objectName: "desktopMediaCard"
        anchors.fill: parent
        compactWidth: root.compactWidth
        availableHeight: root.availableHeight
        player: root.player
        active: root.active && root.visible
        desktopCopyActive: true
        floating: true
        themeColors: root.themeColors
        fallbackSurface: root.backgroundOpacity == null ? root.themeColors.mediaSurface : Qt.alpha(root.themeColors.mediaSurface, root.backgroundOpacity)
        backgroundBrightnessLimit: root.backgroundBrightnessLimit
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
        lyricsMode: root.lyricsMode
        lyric: lyrics.text
        lyricLines: root.lyricsPlayer ? root.lyricLines : []
        lyricIndex: lyrics.currentIndex
        onPreviousRequested: root.actionRequested(player, "previous")
        onPlaybackToggleRequested: root.actionRequested(player, "playPause")
        onNextRequested: root.actionRequested(player, "next")
        onShuffleRequested: root.actionRequested(player, "shuffle")
        onRepeatRequested: root.actionRequested(player, "repeat")
        onLyricsRequested: root.lyricsMode = root.lyricsMode === Media.MediaCard.MultiLine ? Media.MediaCard.LyricsOff : root.lyricsMode + 1
        onSeekRequested: (trackKey, ratio, lyricCue) => root.seekRequested(player, trackKey, ratio, lyricCue)
        onDesktopRequested: root.removeRequested()
    }

    MouseArea {
        id: volume
        objectName: "desktopMediaVolume"
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: grip.left
        anchors.bottom: parent.bottom
        height: grip.height
        enabled: root.active && root.player?.canSetVolume === true && width > 0
        hoverEnabled: enabled
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        property var pressedPlayer: null
        property real preview: 0
        readonly property real level: pressedPlayer ? preview : Math.max(0, Math.min(1, root.player?.volume ?? 0))
        readonly property rect hitRect: Qt.rect(root.x + x, root.y + y, width, height)
        Accessible.role: Accessible.Slider
        Accessible.name: "Player volume"
        Accessible.description: Math.round(level * 100) + "%"
        Accessible.onIncreaseAction: if (enabled)
            root.volumeRequested(root.player, Math.min(1, level + 0.05))
        Accessible.onDecreaseAction: if (enabled)
            root.volumeRequested(root.player, Math.max(0, level - 0.05))

        function ratioAt(x: real): real {
            return Math.max(0, Math.min(1, x / width));
        }

        onPressed: mouse => {
            preview = ratioAt(mouse.x);
            pressedPlayer = root.player;
        }
        onPositionChanged: mouse => {
            if (pressedPlayer)
                preview = ratioAt(mouse.x);
        }
        onReleased: mouse => {
            const player = pressedPlayer;
            pressedPlayer = null;
            if (enabled && player && player === root.player)
                root.volumeRequested(player, ratioAt(mouse.x));
        }
        onEnabledChanged: if (!enabled)
            pressedPlayer = null
        onVisibleChanged: if (!visible)
            pressedPlayer = null
        onHitRectChanged: pressedPlayer = null
        onCanceled: pressedPlayer = null

        Rectangle {
            objectName: "desktopMediaVolumeTrack"
            x: (card.width - width) / 2 - volume.x
            anchors.bottom: parent.bottom
            width: {
                const corner = Math.min(card.radius, card.width / 2, card.height / 2);
                return Math.max(0, card.width - 2 * Math.max(0, corner - radius));
            }
            height: 3
            radius: height / 2
            opacity: 0.75
            visible: volume.enabled && (volume.containsMouse || !!volume.pressedPlayer)
            color: root.themeColors.sliderTrack

            Rectangle {
                // A fill narrower than the cap still meets the card at the bottom tangent.
                x: parent.radius - radius
                width: parent.width * volume.level
                height: parent.height
                radius: Math.min(width / 2, parent.radius)
                color: {
                    const artwork = card.displayedArtworkColor;
                    const base = root.themeColors.text;
                    const strength = root.volumeTintStrength ?? ConfigParser.defaultFloatingVolumeTintStrength;
                    return artwork.a > 0 ? Qt.tint(base, Qt.alpha(artwork, strength)) : base;
                }
            }
        }
    }

    MouseArea {
        id: grip
        objectName: "desktopMediaResize"
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 20
        height: card.bottomPadding
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        cursorShape: Qt.SizeFDiagCursor
        property point start: Qt.point(0, 0)
        property size startBodySize: Qt.size(0, 0)
        property bool heightDragged: false
        onPressed: mouse => {
            start = mapToItem(null, mouse.x, mouse.y);
            startBodySize = Qt.size(root.width, root.height - root.lyricSpace);
            heightDragged = false;
        }
        onPositionChanged: mouse => {
            if (!pressed)
                return;
            const point = mapToItem(null, mouse.x, mouse.y);
            const dy = point.y - start.y;
            heightDragged = heightDragged || dy !== 0;
            root.resizeRequested(startBodySize.width + point.x - start.x, heightDragged ? startBodySize.height + root.lyricSpace + dy : root.height);
        }
    }
}
