pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

QtObject {
    id: root

    required property var nativePlayer
    property bool artworkActive: false
    readonly property string name: root.nativePlayer?.identity ?? ""
    readonly property string desktopEntry: root.nativePlayer?.desktopEntry ?? ""
    readonly property string title: root.nativePlayer?.trackTitle ?? ""
    readonly property string artist: root.nativePlayer?.trackArtist ?? ""
    readonly property string artUrl: root.nativePlayer?.trackArtUrl ?? ""
    readonly property color artworkColor: root.artwork.color
    readonly property string trackUrl: {
        const url = root.nativePlayer?.metadata?.["xesam:url"];
        return typeof url === "string" ? url : "";
    }
    readonly property bool playing: root.nativePlayer?.isPlaying === true
    readonly property bool stopped: root.nativePlayer?.playbackState === MprisPlaybackState.Stopped
    readonly property bool shuffle: root.nativePlayer?.shuffle === true
    readonly property int repeatMode: root.nativePlayer?.loopState === MprisLoopState.Playlist ? 1 : root.nativePlayer?.loopState === MprisLoopState.Track ? 2 : 0
    readonly property int trackKey: root.nativePlayer?.uniqueId ?? -1
    readonly property real duration: root.nativePlayer?.lengthSupported === true && Number.isFinite(root.nativePlayer.length) && root.nativePlayer.length > 0 ? root.nativePlayer.length : 0
    readonly property real position: {
        // Refresh the display without emitting a native position notification.
        const revision = root.positionRevision;
        return root.readPosition();
    }
    readonly property real progress: root.position >= 0 ? Math.min(1, root.position / root.duration) : 0
    readonly property bool canGoPrevious: root.nativePlayer?.canGoPrevious === true
    readonly property bool canGoNext: root.nativePlayer?.canGoNext === true
    readonly property bool canTogglePlaying: root.nativePlayer?.canTogglePlaying === true
    readonly property bool playbackToggleBlocked: playbackCooldown.running || playbackAck.running
    readonly property real volume: root.nativePlayer?.volume ?? 0
    // shortcut: Stremio advertises these controls but changes do not take effect; remove when they work.
    readonly property bool stremioSource: root.desktopEntry === "com.stremio.Stremio"
    readonly property bool canSetVolume: !root.stremioSource && root.nativePlayer?.canControl === true && root.nativePlayer.volumeSupported === true && Number.isFinite(root.volume) && root.volume >= 0
    readonly property bool canShuffle: !root.stremioSource && root.nativePlayer?.canControl === true && root.nativePlayer.shuffleSupported === true
    readonly property bool canRepeat: !root.stremioSource && root.nativePlayer?.canControl === true && root.nativePlayer.loopSupported === true
    // Desktop categories cover browser forks; native IDs cover missing desktop metadata.
    readonly property bool isBrowser: DesktopEntries.byId(root.desktopEntry)?.categories.includes("WebBrowser") === true || /(^|[.\s_-])(firefox|chromium|chrome|zen|brave|vivaldi|opera|edge|browser)(?=$|[.\s_-])/i.test(root.desktopEntry + " " + (root.nativePlayer?.dbusName ?? ""))
    readonly property bool canSeek: !root.isBrowser && root.nativePlayer?.canSeek === true && root.nativePlayer.positionSupported === true && root.duration > 0
    signal positionResynced
    signal mpdSeekConfirmed(real destination)

    property int positionRevision: 0
    property int previousTrackKey: -1
    property var trackClock: null
    property var pausedSeekClock: null
    property var pendingSeek: null
    property var cueSeek: null
    property var queuedSeek: null

    Component.onCompleted: root.previousTrackKey = root.trackKey
    onPlayingChanged: playbackAck.stop()
    onTrackKeyChanged: {
        root.clearSeek();
        root.pausedSeekClock = null;
        const previous = root.previousTrackKey;
        root.previousTrackKey = root.trackKey;
        if (previous < 0 || root.trackKey < 0 || root.desktopEntry !== "mpd-mpris" || root.nativePlayer?.positionSupported !== true) {
            root.trackClock = null;
            return;
        }
        const origin = root.nativePlayer.position;
        root.trackClock = Number.isFinite(origin) ? {
            startedAt: Date.now(),
            origin
        } : null;
    }

    function refreshPosition(): void {
        ++root.positionRevision;
    }

    function toggleMpdPlayback(cooldownMs: int): bool {
        if (root.playbackToggleBlocked)
            return false;
        // Quickshell picks Play or Pause using the last reported state.
        playbackAck.start();
        if (cooldownMs > 0) {
            playbackCooldown.interval = cooldownMs;
            playbackCooldown.start();
        }
        root.nativePlayer.togglePlaying();
        return true;
    }

    function seekMpd(target: real, onReady: var, maySeekCue = null): bool {
        if (root.pendingSeek || root.cueSeek) {
            // Only the latest request matters while the relative base is unknown.
            root.queuedSeek = onReady;
            return true;
        }
        if (maySeekCue) {
            if (!maySeekCue())
                return false;
            if (root.seekMpdCue(target, onReady, maySeekCue))
                return true;
        }
        const current = root.readPosition();
        if (current < 0)
            return false;
        // shortcut: relative Seek uses the fresh MPD queue ID; use SetPosition once repeated files report the correct ID.
        // Leave room for position drift; mpd-mpris skips to the next song on an overshoot.
        const destination = Math.min(target, Math.max(0, root.duration - 1));
        const offset = destination - current;
        if (Math.abs(offset) < 0.001)
            return true;
        root.pendingSeek = {
            target: destination,
            current,
            native: root.nativePlayer.position,
            startedAt: Date.now(),
            playing: root.playing
        };
        seekTimeout.start();
        root.nativePlayer.seek(offset);
        return true;
    }

    function seekMpdCue(target: real, onReady: var, maySeekCue: var): bool {
        const component = Qt.createComponent("MpdSeekPosition.qml");
        if (component.status !== Component.Ready)
            return false;
        const request = component.createObject(root, {
            trackUrl: root.trackUrl,
            trackId: String(root.nativePlayer.metadata?.["mpris:trackid"]),
            destination: target,
            maySeek: maySeekCue
        });
        if (!request)
            return false;
        root.cueSeek = request;
        request.finished.connect(seconds => {
            if (root.cueSeek !== request)
                return;
            const next = root.queuedSeek;
            const fallback = request.fallbackAllowed;
            root.clearSeek();
            if (seconds >= 0 && seconds <= root.duration && !root.stopped) {
                root.trackClock = null;
                root.anchorPausedSeek(seconds, true);
                root.positionResynced();
            } else if (fallback && !next && maySeekCue()) {
                root.seekMpd(target, onReady);
            }
            next?.();
        });
        request.start();
        return true;
    }

    function clearSeek(): void {
        seekTimeout.stop();
        root.pendingSeek = null;
        const request = root.cueSeek;
        root.cueSeek = null;
        request?.destroy();
        root.queuedSeek = null;
    }

    function anchorPausedSeek(seconds: real, protect: bool): void {
        const now = Date.now();
        root.pausedSeekClock = {
            seconds,
            since: now,
            playing: root.playing,
            protectedAt: protect ? now : root.pausedSeekClock.protectedAt
        };
    }

    function pausedSeekPosition(): real {
        const clock = root.pausedSeekClock;
        return clock.seconds + (clock.playing ? Math.max(0, Date.now() - clock.since) / 1000 : 0);
    }

    // The native getter advances between position change notifications.
    function readPosition(): real {
        if (root.duration <= 0 || root.nativePlayer?.positionSupported !== true)
            return -1;
        if (root.pausedSeekClock)
            return root.pausedSeekPosition();
        const seconds = root.nativePlayer.position;
        return Number.isFinite(seconds) ? Math.max(0, seconds - (root.trackClock?.origin ?? 0)) : -1;
    }

    readonly property ArtworkColor artwork: ArtworkColor {
        active: root.artworkActive
        artUrl: root.artUrl
    }

    readonly property ElapsedTimer seekElapsed: ElapsedTimer {}

    readonly property Timer cooldown: Timer {
        id: playbackCooldown
    }
    readonly property Timer acknowledgement: Timer {
        id: playbackAck
        interval: 1000
    }

    readonly property Timer seekConfirmation: Timer {
        id: seekTimeout
        interval: 1000
        onTriggered: root.clearSeek()
    }

    readonly property Connections nativePositionEvents: Connections {
        target: root.desktopEntry === "mpd-mpris" ? root.nativePlayer : null
        function onPlaybackStateChanged() {
            if (root.nativePlayer.playbackState === MprisPlaybackState.Stopped) {
                root.clearSeek();
                root.pausedSeekClock = null;
                root.positionResynced();
            } else if (root.pausedSeekClock) {
                root.anchorPausedSeek(root.pausedSeekPosition(), true);
            }
        }
        function onPositionChanged() {
            if (root.cueSeek)
                return;
            const seconds = root.nativePlayer.position;
            const clock = root.trackClock;
            const seek = root.pendingSeek;
            if (seek) {
                // A refresh can report either native clock without a jump; don't treat it as a seek response.
                const elapsed = seek.playing || root.playing ? Math.max(0, Date.now() - seek.startedAt) / 1000 : 0;
                const distanceFrom = start => Math.max(start - seconds, seconds - (start + elapsed), 0);
                const error = Math.abs(seconds - seek.target);
                if (error <= 1 && error < Math.min(distanceFrom(seek.native), distanceFrom(seek.current))) {
                    const next = root.queuedSeek;
                    root.clearSeek();
                    root.trackClock = null;
                    if (!seek.playing || !root.playing || root.pausedSeekClock)
                        root.anchorPausedSeek(seconds, true);
                    if (next)
                        next();
                    if (!root.pendingSeek)
                        root.mpdSeekConfirmed(seek.target);
                }
            } else if (root.pausedSeekClock) {
                // shortcut: resume rereads Position immediately and after 100 ms; remove this guard when the bridge updates Position on Seeked.
                const protectedRead = Date.now() - root.pausedSeekClock.protectedAt < 500;
                if (!Number.isFinite(seconds) || (protectedRead && Math.abs(seconds - root.pausedSeekPosition()) > 2))
                    return;
                if (!root.playing || protectedRead)
                    root.anchorPausedSeek(seconds, false);
                else
                    root.pausedSeekClock = null;
            } else if (clock) {
                const age = Math.max(0, Date.now() - clock.startedAt);
                // shortcut: early updates can contain the old track's time, remove once the bridge publishes position before metadata.
                if (age >= 250)
                    root.trackClock = null;
                else if (Number.isFinite(seconds))
                    root.trackClock = {
                        startedAt: clock.startedAt,
                        origin: seconds - (root.playing ? age / 1000 : 0)
                    };
            }
            root.positionResynced();
        }
    }
}
