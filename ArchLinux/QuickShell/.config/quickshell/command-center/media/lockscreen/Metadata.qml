pragma ComponentBehavior: Bound
import QtQuick
import "../../common/Config.js" as ConfigParser

Item {
    id: root

    required property var settings
    required property var player
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property var availableRows: {
        const available = {
            artist: artistLabel.text !== "",
            title: titleLabel.text !== "",
            icon: !!root.player
        };
        return root.settings.metadataOrder.map(row => row.filter(name => available[name])).filter(row => row.length > 0);
    }
    readonly property bool hasContent: root.availableRows.length > 0
    readonly property var arrangement: {
        const empty = Qt.rect(0, 0, 0, 0);
        const layout = {
            artist: empty,
            title: empty,
            icon: empty,
            height: 0
        };
        if (root.width <= 0)
            return layout;

        const items = {
            artist: artistLabel,
            title: titleLabel,
            icon: playbackIcon
        };
        const spacing = root.settings.metadataSpacing;
        for (const row of root.availableRows) {
            const names = row.filter(name => items[name].implicitWidth > 0);
            if (names.length === 0)
                continue;

            const iconWidth = names.includes("icon") ? Math.min(playbackIcon.implicitWidth, root.width) : 0;
            const freeWidth = root.width - iconWidth;
            const itemGaps = names.length - 1;
            const textCount = names.length - (iconWidth > 0 ? 1 : 0);
            // Shrink gaps before reducing any text below one pixel of space.
            const gap = itemGaps > 0 ? Math.min(spacing.items, Math.max(0, freeWidth - textCount) / itemGaps) : 0;
            const textSpace = Math.max(0, freeWidth - gap * itemGaps);
            const artistWidth = names.includes("artist") ? artistLabel.implicitWidth : 0;
            const titleWidth = names.includes("title") ? titleLabel.implicitWidth : 0;
            const widths = {
                artist: Math.min(artistWidth, Math.max(textSpace / 2, textSpace - titleWidth)),
                title: Math.min(titleWidth, Math.max(textSpace / 2, textSpace - artistWidth)),
                icon: iconWidth
            };

            const shown = names.filter(name => widths[name] > 0);
            const rowWidth = shown.reduce((total, name) => total + widths[name], gap * (shown.length - 1));
            const rowHeight = Math.max(...shown.map(name => items[name].implicitHeight));
            const space = Math.max(0, root.width - rowWidth);
            let x = root.settings.metadataAlignment === "right" ? space : root.settings.metadataAlignment === "center" ? space / 2 : 0;
            const y = layout.height > 0 ? layout.height + spacing.rows : 0;
            for (const name of shown) {
                const itemHeight = items[name].implicitHeight;
                layout[name] = Qt.rect(x, y + (rowHeight - itemHeight) / 2, widths[name], itemHeight);
                x += widths[name] + gap;
            }
            layout.height = y + rowHeight;
        }
        return layout;
    }

    implicitHeight: root.arrangement.height
    clip: true

    function singleLine(text: string): string {
        return text.replace(/[\r\n\u0085\u2028\u2029]+/g, " ").trim();
    }

    MetadataText {
        id: artistLabel
        objectName: "lockArtist"
        bounds: root.arrangement.artist
        style: root.settings.artistFont
        text: root.singleLine(root.player?.artist ?? "")
        color: "#bca3a3a3"
    }

    MetadataText {
        id: titleLabel
        objectName: "lockTitle"
        bounds: root.arrangement.title
        style: root.settings.titleFont
        text: root.singleLine(root.player?.title ?? "")
        color: "#eea3a3a3"
    }

    Text {
        id: playbackIcon
        objectName: "lockPlaybackIcon"
        x: root.arrangement.icon.x
        y: root.arrangement.icon.y
        width: root.arrangement.icon.width
        visible: width > 0
        textFormat: Text.PlainText
        text: root.player?.playing ? "󰐊" : root.player?.stopped ? "󰓛" : "󰏤"
        font.family: ConfigParser.defaultLockscreenFontFamily
        font.pixelSize: root.settings.playbackIconSize
        color: "#eea3a3a3"
    }

    component MetadataText: ScrollingText {
        required property rect bounds
        required property var style

        x: bounds.x
        y: bounds.y
        width: bounds.width
        visible: width > 0
        active: visible
        trackKey: root.player?.trackKey ?? -1
        font.family: ConfigParser.resolveFontFamily(style.family, root.installedFonts, ConfigParser.defaultLockscreenFontFamily) || ConfigParser.defaultLockscreenFontFamily
        font.weight: style.weight
        font.pixelSize: style.size
    }
}
