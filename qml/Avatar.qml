// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The picture that the vault keeps for an entry, or its first letter.
Rectangle {
    id: avatar
    property string name
    property string image
    property int icon: 0
    property real size: 34
    readonly property string glyph: Say.drawing(icon)
    readonly property color tint: Say.hue(name)
    width: size
    height: size
    radius: size * 0.3
    antialiasing: true
    color: picture.status === Image.Ready ? "transparent" : Qt.alpha(tint, Theme.dark ? 0.3 : 0.16)
    Image {
        id: picture
        anchors { fill: parent; margins: avatar.size * 0.06 }
        source: avatar.image ? "image://vault/" + avatar.image : ""
        sourceSize: Qt.size(size * 2, size * 2)
        fillMode: Image.PreserveAspectFit
        cache: false // nothing of a vault stays after it is locked
        smooth: true
    }
    Glyph { visible: picture.status !== Image.Ready && avatar.glyph !== ""; anchors.centerIn: parent; name: avatar.glyph; size: avatar.size * 0.56; color: letter.color }
    Text {
        id: letter
        visible: picture.status !== Image.Ready && avatar.glyph === ""
        anchors.centerIn: parent
        text: ([...avatar.name.trim()][0] ?? "?").toUpperCase()
        textFormat: Text.PlainText
        color: Theme.dark ? Qt.lighter(avatar.tint, 1.55) : Qt.darker(avatar.tint, 1.15)
        font.pixelSize: avatar.size * 0.46
        font.weight: Font.Bold
    }
}
