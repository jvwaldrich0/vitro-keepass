// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// What was copied, and how long until it is cleared.
Rectangle {
    id: bar
    required property var clip
    property string name // what is said stays while it leaves
    readonly property bool shown: clip.left > 0
    onShownChanged: if (shown) name = clip.what
    Connections { target: bar.clip; function onCopied() { bar.name = bar.clip.what; } }
    anchors.horizontalCenter: parent.horizontalCenter
    y: shown ? parent.height - height - 18 : parent.height + 10
    opacity: shown ? 1 : 0
    visible: opacity > 0
    width: Math.min(parent.width - 32, words.implicitWidth + 62 + end.width + 28)
    height: 40
    radius: 20
    color: Theme.dark ? "#0b0b0d" : "#1d1d20"
    border.color: Qt.rgba(1, 1, 1, 0.14)
    Behavior on y { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Theme.calm } }
    Behavior on width { NumberAnimation { duration: Theme.calm; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.AlertMessage
    Accessible.name: words.text
    Ring { id: ring; x: 11; anchors.verticalCenter: parent.verticalCenter; size: 22; share: bar.clip.left / Math.max(1, bar.clip.seconds); tint: "#5aa9ff" }
    Text { anchors.centerIn: ring; text: bar.clip.left || ""; color: "#f5f5f7"; font.pixelSize: 9; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
    Text { id: words; anchors { left: ring.right; leftMargin: 10; right: end.left; rightMargin: 14; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: qsTr("%1 copied").arg(bar.name); textFormat: Text.PlainText; color: "#f5f5f7"; font.pixelSize: 13 }
    Text {
        id: end
        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        text: qsTr("Clear")
        color: "#5aa9ff"
        font.pixelSize: 13
        font.weight: Font.DemiBold
        MouseArea { anchors { fill: parent; margins: -10 } cursorShape: Qt.PointingHandCursor; onClicked: bar.clip.clear() }
    }
}
