// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs

// Another key for the open vault.
Sheet {
    id: sheet
    required property var app
    property string oldFile
    property bool waiting: false
    glyph: "password"
    title: qsTr("Change the password of the vault")
    first: old.input
    onDismissed: clean()
    function clean() { old.text = oldFile = ""; keys.reset(); waiting = false; }
    function show(keyFile) { clean(); oldFile = keyFile; open = true; }
    function save() {
        if (!keys.ready || waiting)
            return;
        waiting = true;
        app.vault.changeKey(old.text, oldFile, keys.password, keys.keyFile);
    }
    SecretBox { id: old; width: parent.width; hint: qsTr("Current password"); onAccepted: keys.first.input.forceActiveFocus() }
    Chip { glyph: "key"; set: sheet.oldFile !== ""; tint: Theme.accent; text: set ? sheet.oldFile.split("/").pop() : qsTr("Current key file"); removable: set; onRemoved: sheet.oldFile = ""; onClicked: choose.open() }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    KeyFields { id: keys; width: parent.width; name: qsTr("New password"); app: sheet.app; onAccepted: sheet.save() }
    Text { width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.12; text: qsTr("The backups made until now keep the old password."); color: Theme.dim; font.pixelSize: 12 }
    FileDialog { id: choose; title: qsTr("Key file"); onAccepted: sheet.oldFile = sheet.app.control.localPath(selectedFile) }
    Connections {
        target: sheet.app.vault
        enabled: sheet.open
        function onKeyChanged(problem) {
            sheet.waiting = false;
            keys.problem = problem;
            if (problem)
                return;
            sheet.app.control.remember(sheet.app.vault.path, keys.keyFile);
            sheet.open = false;
            sheet.clean();
            sheet.app.toast(qsTr("The vault has a new password"), "check-circle");
        }
    }
    buttons: [
        PillButton { text: qsTr("Cancel"); onClicked: sheet.dismiss() },
        PillButton { primary: true; enabled: keys.ready && !sheet.waiting; text: qsTr("Change"); onClicked: sheet.save() }
    ]
}
