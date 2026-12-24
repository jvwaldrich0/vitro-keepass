// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The pages, the groups and the tags. An entry can be dropped on a group or on the bin.
Item {
    id: side
    required property var app
    property var closed: ({}) // the groups whose own groups are hidden
    readonly property var groups: { // without those inside of a closed one
        const out = [], hidden = new Set();
        for (const g of app.vault.groups) {
            if (hidden.has(g.parent) || (closed[g.parent] && out.some(o => o.id === g.parent)))
                hidden.add(g.id);
            else
                out.push(g);
        }
        return out;
    }

    component Entry: Rectangle {
        id: entry
        property string glyph
        property string name
        property int count: 0
        property string kind
        property string key
        property int depth: 0
        property bool folds: false
        property bool folded: false
        property var drops: null // what happens to an entry dropped here
        signal menu(point at)
        signal fold
        readonly property bool on: !side.app.compact && side.app.kind === kind && side.app.key === key
        width: parent.width
        height: 32
        radius: 10
        color: over.containsDrag ? Qt.alpha(Theme.accent, 0.34) : on ? Qt.alpha(Theme.accent, Theme.dark ? 0.24 : 0.16) : area.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        border.width: activeFocus ? 2 : 0
        border.color: Theme.accent
        activeFocusOnTab: true
        Accessible.role: Accessible.ListItem
        Accessible.name: name
        Accessible.onPressAction: side.app.go(kind, key)
        Keys.onReturnPressed: side.app.go(kind, key)
        Keys.onSpacePressed: side.app.go(kind, key)
        Glyph { x: 10 + entry.depth * 13; anchors.verticalCenter: parent.verticalCenter; size: 17; name: entry.glyph; color: entry.on ? Theme.accent : Theme.dim; Behavior on color { ColorAnimation { duration: Theme.quick } } }
        Text {
            anchors { left: parent.left; leftMargin: 36 + entry.depth * 13; right: number.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            text: entry.name
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: 13
            font.weight: entry.on ? Font.DemiBold : Font.Normal
        }
        Text { id: number; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: entry.folds ? "" : entry.count || ""; color: Theme.dim; font.pixelSize: 11; font.features: ({ "tnum": 1 }) }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? entry.menu(mapToItem(null, mouse.x, mouse.y)) : side.app.go(entry.kind, entry.key)
        }
        GlyphButton { visible: entry.folds; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } width: 24; height: 24; size: 16; activeFocusOnTab: false; glyph: entry.folded ? "chevron-right" : "keyboard-arrow-down"; label: entry.folded ? qsTr("Show its groups") : qsTr("Hide its groups"); onClicked: entry.fold() }
        DropArea { id: over; anchors.fill: parent; enabled: entry.drops !== null; onDropped: entry.drops(side.app.dragged) }
    }
    component Title: Item {
        property alias text: words.text
        default property alias tool: spot.data
        width: parent.width
        height: 40
        Text { id: words; x: 10; anchors { bottom: parent.bottom; bottomMargin: 7 } color: Theme.dim; font.pixelSize: 11; font.weight: Font.DemiBold }
        Item { id: spot; anchors { right: parent.right; rightMargin: 3; bottom: parent.bottom } width: 28; height: 28 }
    }

    Flickable {
        id: flick
        acceptedButtons: Qt.NoButton
        anchors { fill: parent; topMargin: 46; bottomMargin: 46; leftMargin: 8; rightMargin: 8 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: all.height
        Column {
            id: all
            width: parent.width
            spacing: 2
            Entry { glyph: "apps"; name: qsTr("Everything"); kind: "all"; count: side.app.vault.counts.all; drops: item => side.app.vault.move(item.id, side.app.vault.root) }
            Entry { glyph: "schedule"; name: qsTr("One-time codes"); kind: "codes"; count: side.app.vault.counts.codes }
            Entry { glyph: "gpp-maybe"; name: qsTr("Needs attention"); kind: "attention" }
            Title {
                text: qsTr("Groups")
                GlyphButton { glyph: "add"; label: qsTr("New group"); onClicked: side.app.newGroup("") }
            }
            Repeater {
                model: side.groups
                Entry {
                    required property var modelData
                    glyph: "folder"
                    name: modelData.name
                    count: modelData.count
                    depth: Math.min(modelData.depth, 5)
                    folds: modelData.children > 0
                    folded: !!side.closed[modelData.id]
                    kind: "group"
                    key: modelData.id
                    drops: item => side.app.vault.move(item.id, modelData.id)
                    onMenu: at => side.app.groupMenu(modelData, at)
                    onFold: side.closed = Object.assign({}, side.closed, { [modelData.id]: !folded })
                }
            }
            Text { visible: side.groups.length === 0; x: 10; width: parent.width - 20; wrapMode: Text.Wrap; text: qsTr("No groups yet"); color: Theme.faint; font.pixelSize: 12 }
            Title { visible: side.app.vault.tags.length > 0; text: qsTr("Tags") }
            Repeater {
                model: side.app.vault.tags
                Entry { required property var modelData; glyph: "label"; name: modelData.name; count: modelData.count; kind: "tag"; key: modelData.name }
            }
            Item { width: 1; height: 8 }
            Entry { glyph: "delete"; name: qsTr("Bin"); kind: "bin"; count: side.app.vault.counts.bin; drops: item => side.app.drop(item) }
        }
    }
    Thumb { list: flick }

    // the vault, in one line
    Rectangle {
        id: foot
        readonly property bool wrong: side.app.vault.unsaved
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
        height: 32
        radius: 10
        color: touch.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        activeFocusOnTab: true
        border.width: activeFocus ? 2 : 0
        border.color: Theme.accent
        Accessible.role: Accessible.Button
        Accessible.name: wrong ? qsTr("Not saved") : qsTr("Lock %1").arg(side.app.vault.name)
        Accessible.onPressAction: act()
        Keys.onReturnPressed: act()
        function act() { wrong ? side.app.vault.saveNow() : side.app.vault.lock(); }
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 17; name: foot.wrong ? "warning" : side.app.vault.saving ? "save" : touch.containsMouse ? "lock" : "lock-open"; color: foot.wrong ? Theme.warning : Theme.dim }
        Text {
            anchors { left: parent.left; leftMargin: 36; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            text: foot.wrong ? qsTr("Not saved. Try again") : touch.containsMouse ? qsTr("Lock now") : side.app.vault.saving ? qsTr("Saving…") : side.app.vault.name
            textFormat: Text.PlainText
            color: foot.wrong ? Theme.warning : Theme.dim
            font.pixelSize: 12
        }
        MouseArea { id: touch; anchors.fill: parent; hoverEnabled: true; onClicked: foot.act() }
    }
}
