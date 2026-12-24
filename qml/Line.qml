// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// An entry in the list.
Item {
    id: row
    required property var app
    required property var item
    required property int index
    readonly property bool on: app.opened === item.id
    readonly property bool narrow: width < 330
    implicitHeight: 54
    opacity: app.dragged?.id === item.id ? 0.35 : 1
    Accessible.role: Accessible.ListItem
    Accessible.name: item.title
    Accessible.onPressAction: app.open(item.id)

    Rectangle {
        anchors.fill: parent
        radius: 13
        color: row.on ? Qt.alpha(Theme.accent, Theme.dark ? 0.22 : 0.14) : area.containsMouse || hover.hovered ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        border.width: row.ListView.isCurrentItem && row.ListView.view.activeFocus ? 2 : 0
        border.color: Theme.accent
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true
        property point from
        onPressed: mouse => { from = Qt.point(mouse.x, mouse.y); }
        onPositionChanged: mouse => {
            if (!(pressedButtons & Qt.LeftButton) || row.app.compact)
                return;
            const at = mapToItem(null, mouse.x, mouse.y);
            if (row.app.dragged)
                row.app.dragTo(at);
            else if (Math.hypot(mouse.x - from.x, mouse.y - from.y) > 7 && row.app.kind !== "bin")
                row.app.dragStart(row.item, at);
        }
        onReleased: if (row.app.dragged) row.app.dragEnd(true)
        onCanceled: row.app.dragEnd(false)
        onClicked: mouse => {
            row.ListView.view.currentIndex = row.index;
            if (mouse.button === Qt.RightButton)
                row.app.menu(row.item, mapToItem(null, mouse.x, mouse.y));
            else if (Math.hypot(mouse.x - from.x, mouse.y - from.y) <= 7)
                row.app.open(row.item.id);
        }
        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton && row.item.password) row.app.copy(row.item, "Password"); }
    }
    Avatar { id: picture; x: 11; anchors.verticalCenter: parent.verticalCenter; name: row.item.title; image: row.item.image; icon: row.item.icon }
    Column {
        anchors { left: picture.right; leftMargin: 12; right: parent.right; rightMargin: tools.visible ? tools.width + 14 : signs.width + 20; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text { width: parent.width; elide: Text.ElideRight; text: row.item.title || qsTr("Without a title"); textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 14 }
        Text { visible: text !== ""; width: parent.width; elide: Text.ElideRight; text: row.item.note || row.item.username || row.item.host; textFormat: Text.PlainText; color: row.item.note ? Theme.warning : Theme.dim; font.pixelSize: 12 }
    }
    Row {
        id: signs
        visible: !tools.visible
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 8
        Text { visible: !row.narrow && !row.app.opened && ["all", "search", "codes", "attention", "tag"].includes(row.app.kind); anchors.verticalCenter: parent.verticalCenter; text: row.item.place; textFormat: Text.PlainText; color: Theme.faint; font.pixelSize: 11 }
        Glyph { visible: row.item.expired; anchors.verticalCenter: parent.verticalCenter; name: "event-busy"; size: 14; color: Theme.danger }
        Glyph { visible: row.item.files; anchors.verticalCenter: parent.verticalCenter; name: "attach-file"; size: 14; color: Theme.faint }
        Glyph { visible: row.item.code; anchors.verticalCenter: parent.verticalCenter; name: "schedule"; size: 14; color: Theme.faint }
    }
    Row {
        id: tools
        visible: opacity > 0
        opacity: area.containsMouse || hover.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
        anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
        HoverHandler { id: hover }
        GlyphButton { visible: row.item.username !== "" && !row.narrow; activeFocusOnTab: false; glyph: "person"; label: qsTr("Copy username"); onClicked: row.app.copy(row.item, "UserName") }
        GlyphButton { visible: row.item.code; activeFocusOnTab: false; glyph: "schedule"; label: qsTr("Copy code"); onClicked: row.app.copy(row.item, "code") }
        GlyphButton { visible: row.item.password; activeFocusOnTab: false; glyph: "key"; label: qsTr("Copy password"); onClicked: row.app.copy(row.item, "Password") }
    }
}
