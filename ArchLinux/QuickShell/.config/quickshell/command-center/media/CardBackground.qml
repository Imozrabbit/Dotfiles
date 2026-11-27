pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    required property color fillColor
    required property color borderColor
    required property real bodyRadius
    required property real notchWidth
    required property real notchHeight

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        id: outline
        fillColor: root.fillColor
        strokeColor: root.borderColor
        strokeWidth: root.borderColor.a > 0 ? 1 : -1
        joinStyle: ShapePath.MiterJoin

        PathSvg {
            path: {
                const halfBody = Math.min(root.width, root.height - root.notchHeight) / 2;
                if (halfBody <= 0)
                    return "";

                const inset = Math.max(0, Math.min(outline.strokeWidth / 2, halfBody));
                const left = inset;
                const top = root.notchHeight + inset;
                const right = root.width - inset;
                const bottom = root.height - inset;
                const corner = Math.max(0, Math.min(root.bodyRadius, halfBody) - inset);
                const notchLeft = (root.width - root.notchWidth) / 2 + inset;
                const notchRight = root.width - notchLeft;
                const cap = Math.max(0, Math.min(8, root.notchWidth / 2, root.notchHeight) - inset);

                // Trace one perimeter so the translucent fill and border have no internal edge.
                const notch = notchRight > notchLeft && root.notchHeight > 0 ? `
                    H ${notchLeft}
                    V ${inset + cap}
                    A ${cap} ${cap} 0 0 1 ${notchLeft + cap} ${inset}
                    H ${notchRight - cap}
                    A ${cap} ${cap} 0 0 1 ${notchRight} ${inset + cap}
                    V ${top}` : "";
                return `M ${left + corner} ${top}
                    ${notch}
                    H ${right - corner}
                    A ${corner} ${corner} 0 0 1 ${right} ${top + corner}
                    V ${bottom - corner}
                    A ${corner} ${corner} 0 0 1 ${right - corner} ${bottom}
                    H ${left + corner}
                    A ${corner} ${corner} 0 0 1 ${left} ${bottom - corner}
                    V ${top + corner}
                    A ${corner} ${corner} 0 0 1 ${left + corner} ${top}
                    Z`;
            }
        }
    }
}
