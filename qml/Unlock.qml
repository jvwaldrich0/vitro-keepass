// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs

// What is seen while no vault is open: the ones opened before, and the password.
Item {
    id: page
    required property var app
    readonly property var vault: app.vault
    readonly property var recent: app.control.recent
    property string path
    property string keyFile
    property string problem
    property string why // it was locked, when it wasn't the person
    readonly property bool chosen: path !== ""

    function choose(path, keyFile) {
        page.path = path;
        page.keyFile = keyFile;
        problem = "";
        word.text = "";
        word.shown = false;
        ready();
    }
    function ready() { if (chosen && visible) word.input.forceActiveFocus(); }
    function first() { // the last one
        const last = recent.find(r => r.there);
        last ? choose(last.path, last.keyFile) : choose("", "");
    }
    function unlock() {
        if (!chosen || vault.working)
            return;
        problem = "";
        why = "";
        vault.unlock(path, word.text, keyFile);
    }
    function browse() { file.open(); }
    Component.onCompleted: first()
    onVisibleChanged: ready()
    Connections {
        target: page.vault
        function onRefused(text) {
            if (!page.app.creating) {
                page.problem = text;
                shake.restart();
                word.input.forceActiveFocus();
                word.input.selectAll();
            }
        }
        function onOpened() { word.text = ""; page.problem = page.why = ""; page.app.control.remember(page.vault.path, page.app.creating ? "" : page.keyFile); }
        function onLocked(why) { page.why = why; page.first(); }
    }

    Column {
        id: all
        anchors.centerIn: parent
        width: Math.min(384, parent.width - 40)
        spacing: 14
        Image { anchors.horizontalCenter: parent.horizontalCenter; source: "qrc:/icon.svg"; sourceSize: Qt.size(176, 176); width: 88; height: 88 }
        Column {
            width: parent.width
            spacing: 4
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; text: page.chosen ? page.path.split("/").pop().replace(/\.kdbx$/i, "") : qsTr("Your passwords, in glass"); textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 24; font.weight: Font.Bold }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: page.why ? page.why : page.chosen ? qsTr("Locked") : qsTr("Create a vault, or open one of KeePassXC or KeePass."); textFormat: Text.PlainText; color: page.why ? Theme.warning : Theme.dim; font.pixelSize: 13 }
        }
        Column {
            visible: page.chosen
            width: parent.width
            spacing: 10
            SecretBox {
                id: word
                width: parent.width
                implicitHeight: 46
                hint: qsTr("Password")
                enabled: !page.vault.working
                onAccepted: page.unlock()
                transform: Translate { id: nudge }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: nudge; property: "x"; to: 9; duration: Theme.quick / 2 }
                    NumberAnimation { target: nudge; property: "x"; to: -7; duration: Theme.quick / 2 }
                    NumberAnimation { target: nudge; property: "x"; to: 0; duration: Theme.quick; easing.type: Easing.OutBack }
                }
            }
            Text { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; text: page.problem; textFormat: Text.PlainText; color: Theme.danger; font.pixelSize: 12; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
            Item {
                width: parent.width
                height: 34
                Chip { anchors.verticalCenter: parent.verticalCenter; glyph: "key"; set: page.keyFile !== ""; tint: Theme.accent; text: set ? page.keyFile.split("/").pop() : qsTr("Key file"); removable: set; onRemoved: page.keyFile = ""; onClicked: key.open() }
                PillButton { anchors.right: parent.right; height: 34; primary: true; glyph: "lock-open"; enabled: !page.vault.working && (word.text !== "" || page.keyFile !== ""); text: page.vault.working ? qsTr("Opening…") : qsTr("Unlock"); onClicked: page.unlock() }
            }
        }
        Column { // the others
            readonly property var others: page.recent.filter(r => r.path !== page.path)
            visible: others.length > 0
            width: parent.width
            spacing: 2
            topPadding: 6
            Repeater {
                model: parent.others.slice(0, page.height > 640 ? 4 : 2)
                Rectangle {
                    id: line
                    required property var modelData
                    width: parent.width
                    height: 46
                    radius: 13
                    opacity: modelData.there ? 1 : 0.5
                    color: area.containsMouse || away.hovering ? Theme.hover : Theme.row
                    Behavior on color { ColorAnimation { duration: Theme.quick } }
                    border.width: activeFocus ? 2 : 0
                    border.color: Theme.accent
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.name
                    Accessible.onPressAction: pick()
                    Keys.onReturnPressed: pick()
                    Keys.onSpacePressed: pick()
                    function pick() { if (modelData.there) page.choose(modelData.path, modelData.keyFile); }
                    Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "encrypted"; size: 19; color: Theme.dim }
                    Column {
                        x: 44
                        width: parent.width - 84
                        anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; elide: Text.ElideRight; text: line.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 13 }
                        Text { width: parent.width; elide: Text.ElideMiddle; text: line.modelData.there ? line.modelData.folder : qsTr("The file isn't there"); textFormat: Text.PlainText; color: Theme.dim; font.pixelSize: 11 }
                    }
                    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: line.pick() }
                    GlyphButton { id: away; property bool hovering: over.hovered; HoverHandler { id: over } visible: area.containsMouse || hovering; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } glyph: "close"; label: qsTr("Take out of this list"); onClicked: page.app.control.forget(line.modelData.path) }
                }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: page.chosen ? 4 : 10
            spacing: 8
            PillButton { glyph: "folder"; enabled: !page.vault.working; text: page.chosen ? qsTr("Open another") : qsTr("Open a vault"); onClicked: page.browse() }
            PillButton { glyph: "add"; primary: !page.chosen; enabled: !page.vault.working; text: qsTr("New vault"); onClicked: page.app.newVault() }
        }
    }
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: drop => { const url = drop.urls[0]; if (url) page.choose(page.app.control.localPath(url), ""); } }
    FileDialog { id: file; title: qsTr("Open a vault"); nameFilters: [qsTr("Vaults (*.kdbx)"), qsTr("All files (*)")]; onAccepted: page.choose(page.app.control.localPath(selectedFile), "") }
    FileDialog { id: key; title: qsTr("Key file"); onAccepted: { page.keyFile = page.app.control.localPath(selectedFile); page.ready(); } }
}
