pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

QtObject {
    id: root

    property bool active: false
    property string artUrl: ""
    readonly property color color: root.completedSource === root.localSource ? root.completedColor : "transparent"

    readonly property string localSource: /^(?:\/|file:(?:\/\/)?\/)[^/]/i.test(root.artUrl) ? Qt.resolvedUrl(root.artUrl).toString() : ""
    property string inFlight: ""
    property string completedSource: ""
    property color completedColor: "transparent"

    onActiveChanged: if (root.active)
        Qt.callLater(root.startLatest)
    onLocalSourceChanged: if (root.active)
        Qt.callLater(root.startLatest)

    function startLatest(): void {
        const source = root.localSource;
        if (!root.active || !source || root.inFlight || source === root.completedSource)
            return;
        root.inFlight = source;
        quantizer.source = source;
    }

    function finish(): void {
        if (root.inFlight === root.localSource) {
            root.completedColor = quantizer.colors.length ? quantizer.colors[0] : "transparent";
            root.completedSource = root.inFlight;
        }
        quantizer.source = "";
        root.inFlight = "";
        root.startLatest();
    }

    readonly property ColorQuantizer extractor: ColorQuantizer {
        id: quantizer
        depth: 0
        rescaleSize: 32
        // Wait for native job bookkeeping before changing source; cancellation can block.
        onColorsChanged: Qt.callLater(root.finish)
    }
}
