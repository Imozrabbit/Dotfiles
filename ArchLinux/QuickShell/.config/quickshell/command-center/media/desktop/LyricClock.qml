pragma ComponentBehavior: Bound
import QtQuick
import "Lyrics.js" as Lyrics

QtObject {
    id: root

    property var player: null
    property var lines: []
    property string text: ""
    property int currentIndex: -1
    property var seekRead: null
    property var positionAnchor: null

    function anchoredPosition(): real {
        const anchor = root.positionAnchor;
        return anchor.seconds + (anchor.playing ? root.player.seekElapsed.elapsed() - anchor.at : 0);
    }

    function anchorPosition(seconds: real, hold: bool): void {
        const clock = root.player?.seekElapsed;
        root.positionAnchor = clock && !root.player.stopped && Number.isFinite(seconds) && seconds >= 0 ? {
            seconds,
            at: clock.elapsed(),
            playing: root.player.playing,
            hold
        } : null;
    }

    function resetClock(): void {
        const pending = root.seekRead;
        root.seekRead = null;
        pending?.destroy();
        root.positionAnchor = null;
    }

    function sampleSeek(destination: real): void {
        root.resetClock();
        const player = root.player;
        if (!player || root.lines.length === 0 || !player.trackUrl)
            return;
        // Keep the scheduler usable without the Quickshell socket plugin.
        const reader = Qt.createComponent("../mpris/MpdSeekPosition.qml");
        if (reader.status !== Component.Ready)
            return;
        const track = player.trackKey;
        const request = reader.createObject(root, {
            trackUrl: player.trackUrl,
            trackId: String(player.nativePlayer.metadata?.["mpris:trackid"])
        });
        if (!request)
            return;
        root.seekRead = request;
        request.finished.connect((seconds, state) => {
            if (request !== root.seekRead)
                return;
            root.seekRead = null;
            if (player === root.player && player.trackKey === track && player.trackUrl === request.trackUrl && !player.stopped && state === (player.playing ? "play" : "pause") && Number.isFinite(seconds) && seconds >= 0 && seconds <= player.duration && Math.abs(seconds - destination) <= 2) {
                root.anchorPosition(seconds, true);
            }
            request.destroy();
            root.synchronize();
        });
        request.start();
    }

    function synchronize(): void {
        if (root.seekRead)
            return;
        const held = root.positionAnchor?.hold === true;
        const position = !root.player || root.lines.length === 0 ? -1 : held ? root.anchoredPosition() : root.player.readPosition();
        if (!held)
            root.anchorPosition(position, false);
        root.synchronizeAt(position);
    }

    function synchronizeAt(position: real): void {
        const time = root.lines.length > 0 ? Math.round(position * 1000) : -1;
        const index = Lyrics.indexAt(root.lines, time);
        root.currentIndex = index;
        root.text = root.lines[index]?.text ?? "";

        const delay = (root.lines[index + 1]?.time ?? time) - time;
        if (root.player?.playing === true && time >= 0 && delay > 0 && delay <= 2147483647) {
            wakeup.interval = delay;
            wakeup.restart();
        } else {
            wakeup.stop();
        }
    }

    onPlayerChanged: {
        root.resetClock();
        root.synchronize();
    }
    onLinesChanged: {
        if (root.lines.length === 0)
            root.resetClock();
        root.synchronize();
    }

    readonly property Timer timer: Timer {
        id: wakeup
        onTriggered: root.synchronize()
    }

    readonly property Connections playerEvents: Connections {
        target: root.player
        function onPositionResynced() {
            if (root.seekRead && !root.player.stopped)
                return;
            // shortcut: ignore nearby echoes while state reads settle; use explicit seek/position events when exposed.
            const anchor = root.positionAnchor;
            if (anchor?.hold && !root.player.stopped && root.player.seekElapsed.elapsed() - anchor.at < 0.25 && Math.abs(root.player.readPosition() - root.anchoredPosition()) <= 2)
                return;
            root.resetClock();
            root.synchronize();
        }
        function onPlayingChanged() {
            // Playback state arrives before the Position refresh. Freeze or restart the last good clock.
            const position = root.positionAnchor && !root.player.stopped ? root.anchoredPosition() : -1;
            root.resetClock();
            if (position >= 0) {
                root.anchorPosition(position, true);
                root.synchronize();
            } else if (root.player.playing) {
                root.synchronize();
            } else {
                wakeup.stop();
            }
        }
        function onTrackKeyChanged() {
            root.resetClock();
            root.synchronize();
        }
    }

    readonly property Connections seekEvents: Connections {
        target: root.player?.mpdSeekConfirmed ? root.player : null
        function onMpdSeekConfirmed(destination) {
            root.sampleSeek(destination);
        }
        function onPendingSeekChanged() {
            if (root.player.pendingSeek && root.seekRead) {
                root.resetClock();
                root.synchronize();
            }
        }
    }
}
