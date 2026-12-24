// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// A group of things on the glass.
Rectangle {
    id: card
    property string title
    property int pad: 14
    default property alias content: column.data
    property alias tools: row.data
    property alias spacing: column.spacing
    readonly property int head: title ? 30 : 0
    implicitHeight: column.height + head + 2 * pad
    radius: 18
    color: Theme.row
    border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)

    Text {
        visible: card.title !== ""
        anchors { left: parent.left; leftMargin: card.pad + 2; right: row.left; rightMargin: 8 }
        y: card.pad
        height: 20
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: card.title
        textFormat: Text.PlainText
        color: Theme.dim
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }
    Row {
        id: row
        anchors { right: parent.right; rightMargin: card.pad - 4 }
        y: card.pad - 4
        spacing: 2
    }
    Column {
        id: column
        x: card.pad
        y: card.pad + card.head
        width: parent.width - 2 * card.pad
        spacing: 8
    }
}
