pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Services.Mpris

Scope {
    id: root

    required property int playPauseCooldownMs
    property bool enabled: false
    property var panelPlayer: null
    property var desktopPlayer: null
    property var players: []
    readonly property var presentedPlayers: root.enabled ? [root.panelPlayer, root.desktopPlayer].filter((player, index, players) => !!player && root.players.includes(player) && !!player.nativePlayer && players.indexOf(player) === index) : []
    readonly property var progressPlayers: root.presentedPlayers.filter(player => !player.isBrowser && player.nativePlayer.positionSupported && player.duration > 0)
    readonly property bool ticking: root.progressPlayers.some(player => player.playing)

    function isCurrent(player: var): bool {
        return !!player && root.presentedPlayers.includes(player);
    }

    function perform(player: var, action: string): bool {
        if (!root.isCurrent(player))
            return false;
        const native = player.nativePlayer;
        if (action === "previous" && player.canGoPrevious)
            native.previous();
        else if (action === "next" && player.canGoNext)
            native.next();
        else if (action === "playPause" && player.canTogglePlaying) {
            if (player.desktopEntry === "mpd-mpris")
                return player.toggleMpdPlayback(root.playPauseCooldownMs);
            native.togglePlaying();
        } else if (action === "shuffle" && player.canShuffle)
            native.shuffle = !native.shuffle;
        else if (action === "repeat" && player.canRepeat)
            native.loopState = native.loopState === MprisLoopState.None ? MprisLoopState.Playlist : native.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
        else
            return false;
        return true;
    }

    function seek(player: var, trackKey: var, ratio: var, lyricCue = false): bool {
        if (!root.isCurrent(player) || player.trackKey !== trackKey || !player.canSeek || typeof ratio !== "number" || !Number.isFinite(ratio))
            return false;
        const target = Math.max(0, Math.min(1, ratio)) * player.duration;
        if (player.desktopEntry === "mpd-mpris") {
            const maySeekCue = lyricCue ? () => root.desktopPlayer === player && player.trackKey === trackKey && player.canSeek && !player.stopped : null;
            return player.seekMpd(target, () => root.seek(player, trackKey, ratio, lyricCue), maySeekCue);
        }
        player.nativePlayer.position = target;
        return true;
    }

    function setVolume(player: var, ratio: var): bool {
        if (!root.isCurrent(player) || !player.canSetVolume || typeof ratio !== "number" || !Number.isFinite(ratio))
            return false;
        player.nativePlayer.volume = Math.max(0, Math.min(1, ratio));
        return true;
    }

    function refreshPositions(playingOnly: bool): void {
        for (const player of root.progressPlayers) {
            if (!playingOnly || player.playing)
                player.refreshPosition();
        }
    }

    onProgressPlayersChanged: root.refreshPositions(false)

    Instantiator {
        model: Mpris.players
        delegate: Player {
            id: player
            required property var modelData
            nativePlayer: modelData
            artworkActive: root.isCurrent(player) && (root.desktopPlayer === player || player.desktopEntry === "mpd-mpris")
        }
        onObjectAdded: (index, object) => {
            const players = root.players.slice();
            players.splice(index, 0, object);
            root.players = players;
        }
        onObjectRemoved: (index, object) => root.players = root.players.filter(player => player !== object)
    }

    Timer {
        interval: 250
        repeat: true
        running: root.ticking
        onTriggered: root.refreshPositions(true)
    }
}
