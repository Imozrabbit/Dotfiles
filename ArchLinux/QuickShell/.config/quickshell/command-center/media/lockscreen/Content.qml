pragma ComponentBehavior: Bound
import QtQuick
import "../desktop" as Desktop

Item {
    id: root

    property var players: []
    property bool active: false
    property var lines: []
    required property var settings
    readonly property var wheelLines: {
        // Only the last cue at a shared timestamp can become current.
        const first = root.lines.findIndex((line, index) => line.text !== "" && line.time !== root.lines[index + 1]?.time);
        if (first < 0)
            return [];
        if (root.lines[first].time <= 0)
            return root.lines;
        // Keep the highlight empty until the first lyric is due.
        const cues = root.lines.slice(first);
        cues.unshift({
            time: 0,
            text: ""
        });
        return cues;
    }
    readonly property var player: {
        const mpd = root.players.filter(source => source?.desktopEntry === "mpd-mpris");
        return mpd.find(source => source.playing) ?? mpd.find(source => !source.stopped) ?? mpd[0] ?? null;
    }
    readonly property string lyricTrackUrl: root.active && root.player && !root.player.stopped ? root.player.trackUrl : ""
    // A hidden layer can have no geometry until it requests visibility.
    readonly property bool hasContent: metadata.hasContent || root.showLyrics
    readonly property bool showLyrics: root.lyricTrackUrl !== "" && (root.player.playing || pauseGrace.running) && clock.currentIndex >= 0
    readonly property rect lyricsArea: root.paddedArea(root.settings.lyricsPadding)
    readonly property rect metadataArea: root.paddedArea(root.settings.metadataPadding)

    function paddedArea(padding: var): rect {
        // Reset only the axis whose padding leaves no drawable space.
        const fitsWidth = root.width - padding.left - padding.right >= 1;
        const fitsHeight = root.height - padding.top - padding.bottom >= 1;
        const left = fitsWidth ? padding.left : 1;
        const right = fitsWidth ? padding.right : 1;
        const top = fitsHeight ? padding.top : 1;
        const bottom = fitsHeight ? padding.bottom : 1;
        return Qt.rect(left, top, Math.max(0, root.width - left - right), Math.max(0, root.height - top - bottom));
    }

    function anchoredPosition(area: rect, anchor: string, offset: var, itemWidth: real, itemHeight: real): point {
        const remainingWidth = area.width - itemWidth;
        const remainingHeight = area.height - itemHeight;
        const x = anchor.endsWith("left") ? 0 : anchor.endsWith("right") ? remainingWidth : remainingWidth / 2;
        const y = anchor.startsWith("top") ? 0 : anchor.startsWith("bottom") ? remainingHeight : remainingHeight / 2;
        return Qt.point(area.x + offset.x + x, area.y + offset.y + y);
    }

    onPlayerChanged: pauseGrace.stop()

    Timer {
        id: pauseGrace
        interval: 20000
    }

    Connections {
        target: root.player
        function onPlayingChanged() {
            if (!root.player.playing && !root.player.stopped)
                pauseGrace.restart();
            else
                pauseGrace.stop();
        }
        function onStoppedChanged() {
            if (root.player.stopped)
                pauseGrace.stop();
        }
    }

    Desktop.LyricClock {
        id: clock
        player: root.lyricTrackUrl !== "" ? root.player : null
        lines: root.wheelLines
    }

    LyricsWheel {
        id: wheel
        objectName: "lockLyricsWheel"
        readonly property point anchorPosition: root.anchoredPosition(root.lyricsArea, root.settings.lyricsAnchor, root.settings.lyricsOffset, width, height)
        width: Math.min(root.width / 2, 540, root.lyricsArea.width)
        height: Math.min(root.height / 2 * root.settings.lyricsViewportHeightPercent / 100, root.lyricsArea.height)
        x: wheel.anchorPosition.x
        y: wheel.anchorPosition.y
        visible: root.showLyrics && width > 0 && height > 0 && x < root.width && x + width > 0 && y < root.height && y + height > 0
        lines: root.wheelLines
        lineIndex: clock.currentIndex
        trackKey: root.player?.trackKey ?? -1
        playing: root.player?.playing === true
        alignment: root.settings.lyricsAlignment
        gaps: root.settings.lyricsGaps
        lyricsFont: root.settings.lyricsFont
        highlightedLyricsFont: root.settings.highlightedLyricsFont
        outerLyricsFont: root.settings.outerLyricsFont
    }

    Metadata {
        id: metadata
        objectName: "lockMetadata"
        readonly property point anchorPosition: root.anchoredPosition(root.metadataArea, root.settings.metadataAnchor, root.settings.metadataOffset, width, height)
        readonly property bool intersectsScreen: width > 0 && height > 0 && root.metadataArea.height > 0 && x < root.width && x + width > 0 && y < root.height && y + height > 0
        width: Math.min(root.settings.metadataWidth, root.metadataArea.width)
        x: metadata.anchorPosition.x
        y: metadata.anchorPosition.y
        visible: root.active && metadata.intersectsScreen
        settings: root.settings
        player: root.player
    }
}
