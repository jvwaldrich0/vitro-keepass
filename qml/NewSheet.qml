// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs

// A new vault.
Sheet {
    id: sheet
    required property var app
    readonly property bool working: app.vault.working
    glyph: "encrypted"
    title: qsTr("New vault")
    subtitle: qsTr("A KDBX file, which KeePassXC opens too")
    first: name.input
    dismissable: !working
    onDismissed: keys.reset()
    function show() { name.text = ""; keys.reset(); open = true; }
    function save() {
        if (keys.ready && !working)
            where.open();
    }
    TextBox { id: name; width: parent.width; atRight: false; hint: qsTr("Name, as Personal"); input.maximumLength: 80; onAccepted: keys.first.input.forceActiveFocus() }
    KeyFields { id: keys; width: parent.width; app: sheet.app; onAccepted: sheet.save() }
    Text { width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.12; text: qsTr("Nobody can recover this password for you, so choose one that you won't forget."); color: Theme.dim; font.pixelSize: 12 }
    FileDialog {
        id: where
        title: qsTr("Where to keep the vault")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "kdbx"
        nameFilters: [qsTr("Vaults (*.kdbx)")]
        onAccepted: sheet.app.make(sheet.app.control.withSuffix(sheet.app.control.localPath(selectedFile), ".kdbx"), name.text.trim(), keys.password, keys.keyFile)
    }
    Connections {
        target: sheet.app.vault
        enabled: sheet.open
        function onRefused(text) { keys.problem = text; }
        function onOpened() { sheet.open = false; keys.reset(); }
    }
    buttons: [
        PillButton { text: qsTr("Cancel"); enabled: !sheet.working; onClicked: sheet.dismiss() },
        PillButton { primary: true; enabled: keys.ready && !sheet.working; text: sheet.working ? qsTr("Creating…") : qsTr("Choose where to save"); onClicked: sheet.save() }
    ]
}
