// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs

// A new key of a vault: the password twice, and a file if wanted.
Column {
    id: fields
    required property var app
    property alias first: one
    property string keyFile
    property string problem
    property string name: qsTr("Password")
    readonly property string password: one.text
    readonly property bool ready: one.text === two.text && (one.text !== "" || keyFile !== "")
    readonly property var force: app.vault.strength(one.text)
    signal accepted
    spacing: 10
    function reset() { one.text = two.text = keyFile = problem = ""; one.shown = false; }
    SecretBox { id: one; width: parent.width; hint: fields.name; onAccepted: two.input.forceActiveFocus() }
    SecretBox { id: two; width: parent.width; hint: qsTr("The same password again"); shown: one.shown; eye: false; onAccepted: if (fields.ready) fields.accepted() }
    Strength { x: 4; width: parent.width - 8; level: fields.force.level; bits: fields.force.bits }
    Text { visible: two.text !== "" && one.text !== two.text; x: 4; text: qsTr("The two passwords are different."); color: Theme.warning; font.pixelSize: 12 }
    Flow {
        width: parent.width
        spacing: 6
        Chip { glyph: "key"; set: fields.keyFile !== ""; tint: Theme.accent; text: set ? fields.keyFile.split("/").pop() : qsTr("Use a key file too"); removable: set; onRemoved: fields.keyFile = ""; onClicked: choose.open() }
        Chip { visible: fields.keyFile === ""; glyph: "add"; text: qsTr("New key file"); onClicked: make.open() }
    }
    Text { visible: fields.keyFile !== ""; width: parent.width; wrapMode: Text.Wrap; text: qsTr("Without this file the vault doesn't open. Keep a copy of it, away from the vault."); color: Theme.dim; font.pixelSize: 12 }
    Text { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; text: fields.problem; textFormat: Text.PlainText; color: Theme.danger; font.pixelSize: 12 }
    FileDialog { id: choose; title: qsTr("Key file"); onAccepted: fields.keyFile = fields.app.control.localPath(selectedFile) }
    FileDialog {
        id: make
        title: qsTr("New key file")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "keyx"
        nameFilters: [qsTr("Key files (*.keyx)")]
        onAccepted: {
            const path = fields.app.control.localPath(selectedFile);
            fields.problem = fields.app.vault.makeKeyFile(path);
            if (!fields.problem)
                fields.keyFile = path;
        }
    }
}
