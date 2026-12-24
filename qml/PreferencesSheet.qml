// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Locking, the clipboard, the island and the vault.
Sheet {
    id: sheet
    required property var app
    readonly property var control: app.control
    glyph: "settings"
    light: true
    title: qsTr("Preferences")
    subtitle: "Vitro KeePass " + Qt.application.version

    component Choice: Item {
        id: choice
        property string text
        property string note
        property alias on: toggle.on
        signal toggled(bool on)
        width: parent.width
        height: Math.max(26, words.height)
        Column {
            id: words
            width: parent.width - 54
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text { width: parent.width; wrapMode: Text.Wrap; text: choice.text; color: Theme.text; font.pixelSize: 13 }
            Text { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; text: choice.note; color: Theme.dim; font.pixelSize: 11 }
        }
        Toggle { id: toggle; anchors { right: parent.right; verticalCenter: parent.verticalCenter } label: choice.text; onToggled: on => choice.toggled(on) }
    }
    component Amount: Item {
        id: amount
        property string text
        property var values
        property int value
        property var name
        signal chosen(int value)
        width: parent.width
        height: 28
        Text { anchors { left: parent.left; right: chip.left; rightMargin: 8; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: amount.text; color: Theme.text; font.pixelSize: 13 }
        Chip { id: chip; anchors.right: parent.right; set: true; tint: Theme.accent; text: amount.name(amount.value); onClicked: sheet.app.pick(amount.values.map(v => ({ name: amount.name(v) })), amount.values.indexOf(amount.value), mapToItem(null, 0, height + 4), i => amount.chosen(amount.values[i])) }
    }

    Card {
        width: parent.width
        title: qsTr("Safety")
        spacing: 10
        Amount { text: qsTr("Lock when nobody uses it"); values: [1, 2, 5, 10, 30, 60, 0]; value: sheet.control.lockMinutes; name: v => v ? qsTr("%1 min").arg(v) : qsTr("Never"); onChosen: v => sheet.control.lockMinutes = v }
        Amount { text: qsTr("Clear what was copied"); values: [5, 10, 15, 30, 60, 120]; value: sheet.control.clipSeconds; name: v => qsTr("%1 s").arg(v); onChosen: v => sheet.control.clipSeconds = v }
        Choice { text: qsTr("Lock with the screen and when the computer sleeps"); on: sheet.control.lockWithScreen; onToggled: on => sheet.control.lockWithScreen = on }
        Choice { text: qsTr("Closing the window leaves the vault open"); note: qsTr("Until it locks by itself. Without this, closing locks and ends."); on: sheet.control.background; onToggled: on => sheet.control.background = on }
    }
    Card {
        width: parent.width
        title: "Dynamic Island"
        Choice { text: qsTr("Search and copy from the island"); note: qsTr("While the vault is open. The island sees names, never passwords, but any other program of your session could ask for a copy the same way."); on: sheet.control.island; onToggled: on => sheet.control.island = on }
    }
    Card {
        visible: sheet.app.vault.open
        width: parent.width
        title: qsTr("This vault")
        Text { width: parent.width; wrapMode: Text.Wrap; text: sheet.app.vault.protection; color: Theme.dim; font.pixelSize: 11 }
        Flow {
            width: parent.width
            spacing: 8
            PillButton { glyph: "password"; text: qsTr("Change password"); onClicked: { sheet.open = false; sheet.app.changeKey(); } }
            PillButton { glyph: "edit"; text: qsTr("Rename"); onClicked: { sheet.open = false; sheet.app.renameVault(); } }
        }
    }
    buttons: PillButton { primary: true; text: qsTr("Done"); onClicked: sheet.open = false }
}
