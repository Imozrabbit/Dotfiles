pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import "../components"
import "desktop" as Desktop
import "turntable" as Vinyl
import "visualizer" as Visualizer
import "../common/Config.js" as ConfigParser
import "../common/Theme.js" as Theme

Item {
    id: root

    enum LyricsMode {
        LyricsOff,
        OneLine,
        MultiLine
    }

    property var player: null
    property var themeColors: Theme.colors
    property var sourceNames: ({})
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
    property bool active: true
    property bool desktopCopyActive: false
    property bool floating: false
    property real compactWidth: width
    property real availableHeight: Infinity
    property int lyricsMode: MediaCard.LyricsOff
    property string lyric: ""
    property var lyricLines: []
    property int lyricIndex: -1
    readonly property bool lyricsEnabled: root.lyricsMode !== MediaCard.LyricsOff
    readonly property bool multiLineLyrics: root.lyricsMode === MediaCard.MultiLine
    readonly property bool playerCanSeek: root.player?.isBrowser !== true && root.player?.canSeek === true
    readonly property bool mpdSource: root.player?.desktopEntry === "mpd-mpris"
    readonly property bool floatingMpd: root.floating && root.mpdSource
    readonly property url artUrl: typeof root.player?.artUrl === "string" ? root.player.artUrl : ""
    readonly property color artworkColor: root.player?.artworkColor ?? "transparent"
    readonly property color displayedArtworkColor: (turntable.ready ? turntable.view.artStatus : cover.status) === Image.Ready ? root.artworkColor : "transparent"
    readonly property color floatingArtworkColor: root.floatingMpd ? root.displayedArtworkColor : "transparent"
    readonly property bool hasArtworkAccent: root.floatingArtworkColor.a > 0
    readonly property color accentColor: root.hasArtworkAccent ? root.floatingArtworkColor : root.themeColors.tileActive
    readonly property color accentOutlineColor: root.hasArtworkAccent && root.luminance(root.accentColor) + 0.05 < 3 * (root.luminance(root.color) + 0.05) ? "#c0ffffff" : "transparent"
    readonly property color accentHoverColor: {
        if (root.accentOutlineColor.a > 0)
            return Qt.tint(root.accentColor, "#33ffffff");
        const brighter = Qt.lighter(root.accentColor, 1.15);
        return root.hasArtworkAccent && Qt.colorEqual(brighter, root.accentColor) ? Qt.darker(root.accentColor, 1.15) : brighter;
    }
    readonly property bool showLyricsButton: controls.lyricsPositions.length === 6 && root.sourceOverhang + root.baseControlsTop + controls.lyricsPositions[4].y + 40 + root.bottomPadding <= root.availableHeight
    readonly property bool seeking: progress.seeking
    signal previousRequested
    signal playbackToggleRequested
    signal nextRequested
    signal shuffleRequested
    signal repeatRequested
    signal lyricsRequested
    signal desktopRequested
    signal seekRequested(var trackKey, real ratio, bool lyricCue)

    property color fallbackSurface: root.themeColors.mediaSurface
    property var backgroundBrightnessLimit: null
    readonly property var defaultFontSizes: ConfigParser.defaultMediaFontSizes()
    readonly property var textSizes: root.fontSizes ?? root.defaultFontSizes
    readonly property var defaultLyricsFont: ConfigParser.defaultLyricsFont()
    property var installedFonts: Qt.fontFamilies()
    readonly property font surroundingLyricFont: Qt.font({
        family: ConfigParser.resolveFontFamily(root.lyricsFont?.family, root.installedFonts, Theme.textFont),
        weight: root.lyricsFont?.weight ?? root.defaultLyricsFont.weight,
        pixelSize: root.textSizes.lyrics ?? root.defaultFontSizes.lyrics
    })
    readonly property font activeLyricFont: Qt.font({
        family: ConfigParser.resolveFontFamily(root.highlightedLyricsFont?.family, root.installedFonts, Theme.textFont),
        weight: root.highlightedLyricsFont?.weight ?? root.defaultLyricsFont.weight,
        pixelSize: root.textSizes.highlightedLyrics ?? root.defaultFontSizes.highlightedLyrics
    })
    readonly property color activeLyricColor: {
        const base = Qt.color(root.themeColors.muted);
        const artwork = root.floatingArtworkColor;
        const strength = root.highlightedLyricsTintStrength ?? ConfigParser.defaultHighlightedLyricsTintStrength;
        if (artwork.a === 0 || strength === 0)
            return base;
        // Blend toward a pale version of the hue so even maximum strength stays readable.
        const paleArtwork = Qt.tint("#ffffff", Qt.alpha(artwork, 0.25));
        return Qt.alpha(Qt.tint(Qt.alpha(base, 1), Qt.alpha(paleArtwork, strength)), base.a);
    }
    readonly property real metadataX: cover.x + cover.width + 12
    readonly property real metadataWidth: Math.max(0, width - metadataX - 12)
    readonly property real sourceOverhang: root.floating ? 0 : (sourceLabel.height + 6) / 2
    readonly property real sourceCenterY: 2
    readonly property real bottomPadding: 12
    readonly property real artworkRadius: 8
    readonly property real desktopArtLimit: 256
    readonly property real minimumHeaderHeight: 72
    readonly property real compactArtWidth: Math.min(120, Math.max(0, (root.compactWidth - 24) * 0.5))
    readonly property real preferredArtWidth: Math.min(root.desktopArtLimit, root.compactArtWidth + Math.max(0, root.width - root.compactWidth) * 0.3)
    // Size the artwork independently of the text wrapping it enables.
    readonly property real metadataGrowth: (titleText.singleLineHeight - 18) + (artistText.singleLineHeight - 16)
    readonly property real titleArtistSpacing: 9
    readonly property real minimumSeekSpacing: 2
    readonly property real baseControlsTop: root.minimumHeaderHeight + 24 + root.metadataGrowth
    readonly property real baseHeight: root.baseControlsTop + controls.implicitHeight + root.bottomPadding
    // Reserve room for controls before enlarging the artwork on short screens.
    readonly property real compactArtGrowth: Math.max(0, Math.min(root.compactArtWidth - root.minimumHeaderHeight, root.availableHeight - root.baseHeight - root.sourceOverhang))
    // Reserve the minimum separately from the extra space assigned during resize.
    readonly property real lyricSpace: {
        if (!root.showLyricsButton || !root.lyricsEnabled)
            return 0;
        const room = root.availableHeight - root.baseHeight - root.compactArtGrowth - root.sourceOverhang;
        if (root.multiLineLyrics) {
            const lineHeight = Math.ceil(lyricMetrics.lineSpacing);
            const padding = lyricText.topPadding;
            return root.lyricLines.length > 0 && room >= lineHeight + padding ? Math.min(room, 1.75 * (3 * lineHeight + 16) + padding) : 0;
        }
        return root.lyric !== "" && room >= 46 ? Math.min(room, Math.max(46, lyricText.implicitHeight)) : 0;
    }
    readonly property real lyricHeight: {
        if (!root.multiLineLyrics || root.lyricSpace <= 0)
            return root.lyricSpace;
        // Once artwork reaches its width limit, give additional height to the lyrics.
        const bodyHeight = root.baseHeight + Math.max(0, root.preferredArtWidth - root.minimumHeaderHeight);
        return Math.max(root.lyricSpace, root.height - bodyHeight);
    }
    readonly property real naturalHeight: root.baseHeight + root.compactArtGrowth + root.lyricSpace
    readonly property real headerGrowth: Math.max(0, cover.width - root.minimumHeaderHeight)
    readonly property real contentOffsetY: Math.max(0, (root.height - root.baseHeight - root.lyricHeight - root.headerGrowth) / 2)
    readonly property real metadataOffsetY: root.contentOffsetY + root.headerGrowth / 2
    readonly property real titleTop: root.metadataOffsetY + 14
    // Use the same clearance on floating players as on the outlined MPD wave.
    readonly property real lastSeekY: cover.y + cover.height - progress.height / 2 - (root.floating ? 3.5 : 3)
    readonly property real metadataBottom: root.lastSeekY - root.minimumSeekSpacing

    implicitHeight: visible ? naturalHeight : 0
    height: implicitHeight
    property real radius: Theme.radius
    property color color: {
        const tint = root.floatingArtworkColor;
        if (tint.a === 0)
            return root.fallbackSurface;
        const limit = root.backgroundBrightnessLimit ?? ConfigParser.defaultFloatingBackgroundBrightnessLimit;
        const brightest = Math.max(tint.r, tint.g, tint.b);
        const scale = brightest > limit ? limit / brightest : 1;
        return Qt.rgba(tint.r * scale, tint.g * scale, tint.b * scale, root.fallbackSurface.a);
    }

    function metadata(value: var, fallback: string): string {
        return typeof value === "string" && value.trim() !== "" ? value : fallback;
    }

    function luminance(value: color): real {
        const linear = channel => channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
        return 0.2126 * linear(value.r) + 0.7152 * linear(value.g) + 0.0722 * linear(value.b);
    }

    component MediaButton: ActionTile {
        id: mediaButton
        property bool active: false
        property bool accentGlyph: active
        readonly property color baseColor: accentGlyph ? root.accentColor : root.themeColors.text
        readonly property color highlightedColor: {
            const brighter = accentGlyph ? root.accentHoverColor : Qt.lighter(mediaButton.baseColor, 1.15);
            return brighter.toString() === mediaButton.baseColor.toString() ? Qt.darker(mediaButton.baseColor, 1.15) : brighter;
        }
        themeColors: root.themeColors
        implicitWidth: 32
        implicitHeight: 40
        focusPolicy: root.floating ? Qt.NoFocus : Qt.StrongFocus
        background: null
        iconColor: {
            if (!enabled)
                return baseColor;
            if (down)
                return Qt.darker(baseColor, 1.25);
            return hovered || visualFocus ? highlightedColor : baseColor;
        }
        iconOutlineColor: {
            if (!accentGlyph || !root.hasArtworkAccent)
                return "transparent";
            if (root.accentOutlineColor.a > 0)
                return root.accentOutlineColor;
            return Qt.colorEqual(root.accentColor, root.themeColors.text) ? "black" : "transparent";
        }
    }

    component MediaToggle: MediaButton {
        id: toggle
        accentGlyph: false

        TextMetrics {
            id: glyphMetrics
            text: toggle.glyph
            font: (toggle.contentItem as Text).font
            renderType: (toggle.contentItem as Text).renderType
        }

        Rectangle {
            objectName: "mediaSelectedDot"
            visible: toggle.active
            x: {
                const label = toggle.contentItem;
                const ink = glyphMetrics.tightBoundingRect;
                const textLeft = label.x + (label.width - glyphMetrics.advanceWidth) / 2;
                return textLeft + ink.x + (ink.width - width) / 2;
            }
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            width: 4
            height: width
            radius: width / 2
            color: root.accentOutlineColor.a > 0 ? root.themeColors.text : root.accentColor
        }
    }

    CardBackground {
        objectName: "mediaCardBackground"
        y: root.floating ? 0 : root.sourceCenterY - root.sourceOverhang
        width: root.width
        height: root.height - y
        bodyRadius: root.radius
        notchWidth: root.floating ? 0 : Math.min(sourceLabel.width + 16, Math.max(0, root.width - 24))
        notchHeight: -y
        fillColor: root.color
        borderColor: root.themeColors.sectionBorder
    }

    Visualizer.Spectrum {
        objectName: "mediaSpectrum"
        anchors.fill: parent
        compactWidth: root.compactWidth
        radius: root.radius
        levels: root.active && root.player ? root.spectrumLevels : []
        themeColors: root.themeColors
        artworkTint: {
            if (!root.hasArtworkAccent)
                return "transparent";
            const strength = root.cavaTintStrength ?? ConfigParser.defaultFloatingCavaTintStrength;
            // The spectrum uses its own alpha; only borrow the text color's RGB.
            return Qt.tint(Qt.alpha(root.themeColors.text, 1), Qt.alpha(root.floatingArtworkColor, strength));
        }
    }

    Image {
        id: cover
        objectName: "mediaCover"
        x: 12
        y: root.contentOffsetY + 12 + Math.max(0, (root.minimumHeaderHeight - height) / 2)
        readonly property int decodeSide: Math.ceil((root.floating ? root.desktopArtLimit : width) * Screen.devicePixelRatio)
        // Grow only into spare height so the artwork never displaces controls or the footer.
        width: root.floating ? Math.max(0, Math.min(root.preferredArtWidth, root.minimumHeaderHeight + root.height - root.baseHeight - root.lyricHeight)) : root.compactArtWidth
        height: width
        source: turntable.ready ? "" : root.artUrl
        asynchronous: true
        // Resizing the floating card must not reload the art on every drag update.
        sourceSize: Qt.size(decodeSide, decodeSide)
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready && !turntable.ready
        // Keep artwork visible if Qt Quick is using its shaderless software renderer.
        layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: coverMask
        }
    }

    Loader {
        id: turntable
        readonly property Vinyl.Turntable view: item as Vinyl.Turntable
        readonly property bool ready: view?.ready === true
        anchors.fill: cover
        active: root.mpdSource
        sourceComponent: Vinyl.Turntable {
            objectName: "mediaTurntable"
            decodeSide: cover.decodeSide
            trackDuration: root.floatingMpd ? (root.player?.duration ?? 0) : 0
            secondsPerRotation: root.turntableSecondsPerRotation ?? ConfigParser.defaultTurntableSecondsPerRotation
            baseTintStrength: root.turntableBaseTintStrength ?? ConfigParser.defaultTurntableBaseTintStrength
            deckSvg: root.turntableDeckSvg
            artworkColor: root.artworkColor
            active: root.active
            playing: root.player?.playing === true
            artUrl: root.artUrl
        }
    }

    Rectangle {
        id: coverMask
        anchors.fill: cover
        radius: root.artworkRadius
        visible: false
        layer.enabled: cover.layer.enabled
    }

    Rectangle {
        objectName: "mediaArtworkFallback"
        x: cover.x
        y: cover.y
        width: cover.width
        height: cover.height
        radius: root.artworkRadius
        color: root.themeColors.gridTile
        visible: cover.status !== Image.Ready && !turntable.ready

        Text {
            anchors.fill: parent
            text: "󰝚"
            font.family: Theme.iconFont
            font.pixelSize: 24
            color: root.themeColors.muted
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    Text {
        id: titleText
        objectName: "mediaTitle"
        readonly property real toggleInset: y >= desktopToggle.y + desktopToggle.height ? 0 : Math.max(0, root.metadataX + root.metadataWidth - desktopToggle.x + 4)
        readonly property real singleLineHeight: root.textSizes.title > root.defaultFontSizes.title || font.family !== Theme.textFont || font.weight !== Font.Bold ? Math.max(18, Math.ceil(titleMetrics.height)) : 18
        // Give narrow titles room to elide before adding a matching left inset.
        x: root.metadataX + Math.min(toggleInset, Math.max(0, root.metadataWidth - toggleInset - 2 * font.pixelSize))
        y: {
            const earliest = cover.y - 2;
            const preferred = root.titleTop - 6;
            const latest = root.metadataBottom - singleLineHeight - root.titleArtistSpacing - artistText.singleLineHeight;
            return latest >= earliest ? Math.max(earliest, Math.min(preferred, latest)) : Math.min(root.titleTop, Math.max(earliest, preferred));
        }
        width: Math.max(0, root.metadataX + root.metadataWidth - x - toggleInset)
        height: {
            if (root.floating)
                return singleLineHeight + root.titleArtistSpacing;
            const room = root.metadataBottom - y - root.titleArtistSpacing - artistText.singleLineHeight;
            return implicitHeight > Math.ceil(titleMetrics.height) && implicitHeight <= room ? Math.max(singleLineHeight, implicitHeight) : singleLineHeight;
        }
        text: root.player ? root.metadata(root.player.title, "Unknown track") : "Nothing playing"
        font.family: ConfigParser.resolveFontFamily(root.titleFont?.family, root.installedFonts, Theme.textFont) || Theme.textFont
        font.pixelSize: root.textSizes.title
        font.weight: root.titleFont?.weight ?? Font.Bold
        color: root.themeColors.text
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: root.player ? 2 : 1
        elide: Text.ElideRight
        textFormat: Text.PlainText
        clip: true

        FontMetrics {
            id: titleMetrics
            font: titleText.font
        }
    }

    Text {
        id: artistText
        objectName: "mediaArtist"
        readonly property real singleLineHeight: root.textSizes.artist > root.defaultFontSizes.artist || font.family !== Theme.textFont || font.weight !== Font.Normal ? Math.max(16, Math.ceil(artistMetrics.height)) : 16
        x: root.metadataX
        // Keep the floating slot at the short-title position even when text wraps.
        y: titleText.y + (root.floating ? titleText.singleLineHeight : titleText.height) + root.titleArtistSpacing
        width: root.metadataWidth
        height: {
            if (root.floating)
                return progress.y - y - root.minimumSeekSpacing;
            const room = root.metadataBottom - y;
            return implicitHeight > Math.ceil(artistMetrics.height) && implicitHeight <= room ? Math.max(singleLineHeight, implicitHeight) : singleLineHeight;
        }
        text: root.player ? root.metadata(root.player.artist, "Unknown artist") : ""
        font.family: ConfigParser.resolveFontFamily(root.artistFont?.family, root.installedFonts, Theme.textFont) || Theme.textFont
        font.pixelSize: root.textSizes.artist
        font.weight: root.artistFont?.weight ?? Font.Normal
        color: root.themeColors.muted
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        textFormat: Text.PlainText
        clip: true

        FontMetrics {
            id: artistMetrics
            font: artistText.font
        }
    }

    Rectangle {
        id: lyricBackground
        objectName: "mediaLyricBackground"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: lyricText.top
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        bottomLeftRadius: root.radius
        bottomRightRadius: root.radius
        // Shade the rendered background, even when the card is translucent.
        color: root.themeColors.mediaLyricsBackground
        visible: root.lyricHeight > 0

        Rectangle {
            width: parent.width
            height: 1
            color: root.themeColors.text
            opacity: 0.04
        }
    }

    Text {
        id: lyricText
        objectName: "mediaLyric"
        x: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomPadding
        width: Math.max(0, root.width - 24)
        height: root.lyricHeight
        topPadding: anchors.bottomMargin + lyricBackground.anchors.topMargin
        visible: !root.multiLineLyrics && height > 0
        text: root.lyric
        color: root.activeLyricColor
        font: root.activeLyricFont
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: implicitHeight > height ? Text.AlignTop : Text.AlignVCenter
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        clip: true

        FontMetrics {
            id: lyricMetrics
            font: root.surroundingLyricFont
        }
    }

    Loader {
        x: lyricText.x
        y: lyricText.y + lyricText.topPadding
        width: lyricText.width
        height: Math.max(0, lyricText.height - lyricText.topPadding)
        active: root.multiLineLyrics && root.lyricHeight > 0
        sourceComponent: Desktop.LyricsViewport {
            lines: root.lyricLines
            lineIndex: root.lyricIndex
            lyricFont: root.surroundingLyricFont
            highlightedLyricFont: root.activeLyricFont
            lyricColor: root.themeColors.muted
            highlightedLyricColor: root.activeLyricColor
            lineSpacing: root.lyricsLineSpacing ?? ConfigParser.defaultLyricsLineSpacing
            followDelayMs: root.lyricsFollowDelayMs ?? ConfigParser.defaultLyricsFollowDelayMs
            seekable: root.active && root.playerCanSeek
            trackKey: root.player?.trackKey ?? null
            duration: root.player?.duration ?? 0
            onSeekRequested: (trackKey, ratio) => root.seekRequested(trackKey, ratio, true)
        }
    }

    Text {
        id: sourceLabel
        objectName: "mediaSource"
        visible: !root.floating
        x: (root.width - width) / 2
        y: root.sourceCenterY - height / 2
        width: Math.min(implicitWidth, Math.max(0, root.width - 2 * (desktopToggle.width + 8)))
        height: 14
        text: {
            const id = root.player?.desktopEntry;
            const original = id === "mpd-mpris" ? "MPD" : root.player ? root.metadata(root.player.name, "Player") : "Media";
            return typeof id === "string" && root.sourceNames && Object.prototype.hasOwnProperty.call(root.sourceNames, id) ? root.metadata(root.sourceNames[id], original) : original;
        }
        color: root.themeColors.text
        font.family: Theme.textFont
        font.pixelSize: 10
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        clip: true
    }

    MediaButton {
        id: desktopToggle
        objectName: "mediaToDesktop"
        x: Math.max(0, root.width - width)
        y: 0
        implicitHeight: 32
        glyph: root.desktopCopyActive ? "󱂬" : "󰏌"
        tooltip: root.desktopCopyActive ? "Remove desktop copy" : "To desktop"
        active: root.desktopCopyActive
        accentGlyph: active && !root.floating
        enabled: root.active && (!!root.player || root.desktopCopyActive)
        Accessible.checkable: true
        Accessible.checked: root.desktopCopyActive
        Accessible.description: root.desktopCopyActive ? "Remove only desktop copy; original stays in panel" : "Create live copy on focused monitor"
        onClicked: root.desktopRequested()
    }

    MediaProgress {
        id: progress
        objectName: "mediaProgress"
        x: root.metadataX
        y: {
            const artistHeight = root.floating ? artistText.singleLineHeight : artistText.height;
            const closest = artistText.y + artistHeight + root.minimumSeekSpacing;
            const preferred = closest + 9 + root.titleTop - titleText.y;
            return Math.max(closest, Math.min(preferred, root.lastSeekY));
        }
        width: root.metadataWidth
        height: implicitHeight
        progress: root.player?.progress ?? 0
        playing: root.active && root.player?.playing === true
        decorativeWave: !!root.player && !root.playerCanSeek
        seekable: root.active && root.playerCanSeek
        keyboardEnabled: !root.floating
        seekPlayer: root.player
        trackKey: root.player?.trackKey ?? null
        onSeekRequested: ratio => root.seekRequested(root.player?.trackKey, ratio, false)
        waveColor: root.accentColor
        waveOutlineColor: root.accentOutlineColor
        trackColor: root.themeColors.sliderTrack
    }

    Item {
        id: controls
        objectName: "mediaControls"
        width: Math.max(0, root.width - 24)
        x: (root.width - width) / 2
        y: Math.max(root.baseControlsTop + root.headerGrowth, root.height - height - root.bottomPadding - root.lyricHeight)
        implicitHeight: positions[4].y + 40
        height: implicitHeight
        readonly property var lyricsPositions: root.floatingMpd && width >= 68 ? layoutButtons(true) : []
        readonly property var positions: root.showLyricsButton ? lyricsPositions : layoutButtons(false)

        function layoutButtons(withLyrics: bool): var {
            const widths = [32, 32, 40, 32, 32];
            if (withLyrics)
                widths.push(32);
            const rows = [[]];
            let used = 0;
            for (let index = 0; index < widths.length; ++index) {
                // Check Repeat and Lyrics together so they wrap as a pair.
                const needed = widths[index] + (withLyrics && index === 4 ? 4 + widths[5] : 0);
                if (used && used + 4 + needed > width) {
                    rows.push([]);
                    used = 0;
                }
                rows[rows.length - 1].push(index);
                used += (used ? 4 : 0) + widths[index];
            }
            const result = [];
            rows.forEach((row, rowIndex) => {
                const slotWidth = width / row.length;
                row.forEach((index, slot) => {
                    result[index] = {
                        x: (slot + 0.5) * slotWidth - widths[index] / 2,
                        y: rowIndex * 44
                    };
                });
            });
            return result;
        }

        MediaToggle {
            objectName: "mediaShuffle"
            x: controls.positions[0].x
            y: controls.positions[0].y
            glyph: "󰒝"
            tooltip: "Shuffle"
            enabled: root.active && root.player?.canShuffle === true
            active: root.player?.shuffle === true
            Accessible.checkable: true
            Accessible.checked: root.player?.shuffle === true
            onClicked: root.shuffleRequested()
        }
        MediaButton {
            objectName: "mediaPrevious"
            x: controls.positions[1].x
            y: controls.positions[1].y
            glyph: "󰒮"
            tooltip: "Previous track"
            enabled: root.active && root.player?.canGoPrevious === true
            onClicked: root.previousRequested()
        }
        ActionTile {
            objectName: "mediaPlayback"
            x: controls.positions[2].x
            y: controls.positions[2].y
            themeColors: root.themeColors
            implicitWidth: 40
            implicitHeight: 40
            focusPolicy: root.floating ? Qt.NoFocus : Qt.StrongFocus
            glyph: root.player?.playing === true ? "󰏤" : "󰐊"
            tooltip: "Play / pause"
            enabled: root.active && root.player?.canTogglePlaying === true && root.player?.playbackToggleBlocked !== true
            Accessible.name: root.player?.playing === true ? "Pause" : "Play"
            fillColor: root.accentColor
            hoverColor: root.accentHoverColor
            iconColor: {
                if (!root.hasArtworkAccent)
                    return root.themeColors.onActive;
                const fill = (background as Rectangle)?.color ?? root.accentColor;
                return root.luminance(fill) > 0.179 ? "black" : "white";
            }
            onClicked: root.playbackToggleRequested()
        }
        MediaButton {
            objectName: "mediaNext"
            x: controls.positions[3].x
            y: controls.positions[3].y
            glyph: "󰒭"
            tooltip: "Next track"
            enabled: root.active && root.player?.canGoNext === true
            onClicked: root.nextRequested()
        }
        MediaToggle {
            objectName: "mediaRepeat"
            x: controls.positions[4].x
            y: controls.positions[4].y
            glyph: root.player?.repeatMode === 2 ? "󰑘" : "󰑖"
            tooltip: "Repeat"
            enabled: root.active && root.player?.canRepeat === true
            active: root.player?.repeatMode === 1 || root.player?.repeatMode === 2
            Accessible.description: "Repeat " + (root.player?.repeatMode === 2 ? "one track" : root.player?.repeatMode === 1 ? "playlist" : "off")
            onClicked: root.repeatRequested()
        }
        MediaToggle {
            objectName: "mediaLyricsToggle"
            visible: root.showLyricsButton
            enabled: root.active && visible && root.lyricLines.length > 0
            x: controls.positions[5]?.x ?? 0
            y: controls.positions[5]?.y ?? 0
            glyph: "󰨖"
            active: root.lyricsEnabled
            Accessible.name: root.multiLineLyrics ? "Lyrics: Multi-line" : root.lyricsEnabled ? "Lyrics: One line" : "Lyrics: Off"
            Accessible.checkable: true
            Accessible.checked: root.lyricsEnabled
            onClicked: root.lyricsRequested()
        }
    }
}
