import QtQuick

Item {
    id: glyph
    required property string path
    property color tint: Theme.secondary
    property bool filled: false
    property int size: 18

    implicitWidth: size
    implicitHeight: size
    Image {
        anchors.fill: parent
        sourceSize: Qt.size(glyph.size * 2, glyph.size * 2)
        source: glyph.path ? "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">' + '<path fill="' + (glyph.filled ? glyph.tint : "none") + '" stroke="' + glyph.tint + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" d="' + glyph.path + '"/></svg>') : ""
    }
}
