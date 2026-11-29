pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import "../../common/Config.js" as ConfigParser

Item {
    id: root

    required property var lines
    required property int lineIndex
    required property int trackKey
    required property bool playing
    required property string alignment
    required property var gaps
    required property var lyricsFont
    required property var highlightedLyricsFont
    required property var outerLyricsFont
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property font normalFont: root.resolveFont(root.lyricsFont, ConfigParser.defaultLockscreenFontFamily)
    readonly property font outerFont: root.resolveFont(root.outerLyricsFont, root.normalFont.family)
    readonly property font activeFont: root.resolveFont(root.highlightedLyricsFont, ConfigParser.defaultLockscreenFontFamily)
    readonly property real cueCenter: currentCue.y + currentCue.height / 2
    property int shownIndex: -1
    property real scrollOffset: 0

    clip: true

    function resolveFont(style: var, fallbackFamily: string): font {
        return Qt.font({
            family: ConfigParser.resolveFontFamily(style.family, root.installedFonts, fallbackFamily),
            weight: style.weight,
            pixelSize: style.size
        });
    }

    function resetCenter(): void {
        follow.stop();
        root.scrollOffset = 0;
        root.shownIndex = root.lineIndex;
    }

    function advance(): void {
        if (root.lineIndex === root.shownIndex)
            return;
        if (!root.visible || !root.playing || root.shownIndex < 0 || root.lineIndex !== root.shownIndex + 1) {
            root.resetCenter();
            return;
        }

        // Start the new highlight where the upcoming lyric was on screen.
        rows.forceLayout();
        const offset = root.scrollOffset + nextCue.y + nextCue.height / 2 - root.cueCenter;
        follow.stop();
        root.shownIndex = root.lineIndex;
        root.scrollOffset = offset;
        follow.start();
    }

    onLineIndexChanged: Qt.callLater(root.advance)
    onLinesChanged: root.resetCenter()
    onTrackKeyChanged: root.resetCenter()
    onVisibleChanged: root.resetCenter()
    onWidthChanged: root.resetCenter()
    onHeightChanged: root.resetCenter()
    onNormalFontChanged: root.resetCenter()
    onActiveFontChanged: root.resetCenter()
    onOuterFontChanged: root.resetCenter()
    Component.onCompleted: root.resetCenter()

    NumberAnimation {
        id: follow
        target: root
        property: "scrollOffset"
        to: 0
        duration: 250
        easing.type: Easing.OutCubic
    }

    Item {
        id: fadedLyrics
        anchors.fill: parent
        layer.enabled: visible && width > 0 && height > 0 && GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        Column {
            id: rows
            y: root.height / 2 - root.cueCenter + root.scrollOffset
            width: root.width

            Cue {
                offset: -2
            }
            Item {
                width: 1
                height: root.gaps.outer
            }
            Cue {
                offset: -1
            }
            Item {
                width: 1
                height: root.gaps.inner
            }
            Cue {
                id: currentCue
                offset: 0
            }
            Item {
                width: 1
                height: root.gaps.inner
            }
            Cue {
                id: nextCue
                offset: 1
            }
            Item {
                width: 1
                height: root.gaps.outer
            }
            Cue {
                offset: 2
            }
        }
    }

    Rectangle {
        id: fadeMask
        anchors.fill: parent
        visible: false
        layer.enabled: fadedLyrics.layer.enabled
        readonly property real edge: height > 0 ? Math.min(12 / height, 0.25) : 0
        gradient: Gradient {
            GradientStop {
                position: 0
                color: "transparent"
            }
            GradientStop {
                position: fadeMask.edge
                color: "white"
            }
            GradientStop {
                position: 1 - fadeMask.edge
                color: "white"
            }
            GradientStop {
                position: 1
                color: "transparent"
            }
        }
    }

    component Cue: Item {
        id: cue

        required property int offset
        readonly property int distance: Math.abs(offset)

        width: root.width
        height: lyric.height

        Text {
            id: lyric
            objectName: "lockLyricText"
            width: cue.width
            text: root.shownIndex < 0 ? "" : root.lines[root.shownIndex + cue.offset]?.text ?? ""
            textFormat: Text.PlainText
            horizontalAlignment: root.alignment === "left" ? Text.AlignLeft : root.alignment === "center" ? Text.AlignHCenter : Text.AlignRight
            wrapMode: Text.Wrap
            font: cue.distance === 0 ? root.activeFont : cue.distance === 1 ? root.normalFont : root.outerFont
            color: cue.distance === 0 ? "#eea3a3a3" : "#9ca3a3a3"
        }
    }
}
