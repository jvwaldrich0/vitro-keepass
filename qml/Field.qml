// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// One thing of an entry: a click copies it.
Rectangle {
    id: field
    property string label
    property string value
    property string shown // a secret, while it is seen
    property bool hidden: false // it is a secret
    property bool link: false
    default property alias tools: more.data
    signal copied
    signal eyed
    signal followed
    readonly property bool seen: shown !== ""
    width: parent?.width ?? 0
    height: Math.max(54, words.height + 20)
    radius: 13
    color: area.containsMouse ? Theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    border.width: activeFocus ? 2 : 0
    border.color: Theme.accent
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Copy %1").arg(label)
    Accessible.onPressAction: copied()
    Keys.onReturnPressed: copied()
    Keys.onSpacePressed: copied()
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: field.copied() }
    Column {
        id: words
        x: 12
        width: parent.width - 24 - row.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text { width: parent.width; elide: Text.ElideRight; text: field.label; textFormat: Text.PlainText; color: Theme.dim; font.pixelSize: 11 }
        Text {
            width: parent.width
            wrapMode: field.seen ? Text.WrapAnywhere : Text.NoWrap
            elide: field.seen ? Text.ElideNone : Text.ElideRight
            text: field.hidden ? (field.seen ? Say.colored(field.shown) : "••••••••••••") : field.value
            textFormat: field.seen ? Text.StyledText : Text.PlainText
            color: Theme.text
            font.pixelSize: 14
            font.family: field.seen ? "monospace" : Qt.application.font.family
            font.letterSpacing: field.hidden && !field.seen ? 1.5 : 0
            Accessible.ignored: field.hidden // a screen reader hears that it can be copied, not what it is
        }
    }
    Row {
        id: row
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        Row { id: more; anchors.verticalCenter: parent.verticalCenter }
        GlyphButton { visible: field.link; activeFocusOnTab: false; glyph: "open-in-new"; label: qsTr("Open in the browser"); onClicked: field.followed() }
        GlyphButton { visible: field.hidden; glyph: field.seen ? "visibility-off" : "visibility"; label: field.seen ? qsTr("Hide") : qsTr("Show"); onClicked: field.eyed() }
        GlyphButton { activeFocusOnTab: false; glyph: "content-copy"; size: 16; label: qsTr("Copy"); onClicked: field.copied() }
    }
}
