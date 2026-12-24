// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes

// How much time is left.
Shape {
    id: ring
    property real share: 1
    property color tint: Theme.accent
    property real size: 20
    width: size
    height: size
    antialiasing: true
    preferredRendererType: Shape.CurveRenderer
    Behavior on share { enabled: ring.visible && Theme.pace > 0; NumberAnimation { duration: 240 } }
    ShapePath {
        strokeWidth: 2.4
        strokeColor: Qt.alpha(ring.tint, 0.24)
        fillColor: "transparent"
        PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 2; radiusY: radiusX; sweepAngle: 360 }
    }
    ShapePath {
        strokeWidth: 2.4
        strokeColor: ring.tint
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * Math.max(0.001, Math.min(1, ring.share)) }
    }
}
