// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs

// The open entry. It is edited in the same place.
Rectangle {
    id: panel
    required property var app
    readonly property var vault: app.vault
    property var it: null
    property string shownId
    property var seen: ({}) // the secrets that are on the screen now
    property bool past: false // the history is open
    readonly property bool editing: editor.open
    readonly property alias editor: editor
    radius: 18
    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(1, 1, 1, 0.6)
    border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)

    function follow() {
        const id = app.opened, fresh = id !== shownId;
        if (fresh)
            seen = {};
        if (!id) { // what was there stays while the panel leaves
            shownId = "";
            return;
        }
        const now = vault.entry(id);
        if (!now.id) {
            if (!fresh)
                app.open("");
            return; // a new one that is still being saved comes with the next change
        }
        shownId = id;
        it = now;
        if (fresh) {
            past = false;
            flick.contentY = 0;
            come.restart();
        }
        clock.look();
    }
    function toggle(name) {
        const next = Object.assign({}, seen);
        next[name] ? delete next[name] : next[name] = vault.reveal(shownId, name);
        seen = next;
    }
    function forget() { seen = {}; it = null; shownId = ""; }
    function edit() { if (it && !it.binned) editor.show(it); }
    Component.onCompleted: follow()
    Connections { target: panel.app; function onOpenedChanged() { panel.follow(); } }
    Connections { target: panel.vault; function onChanged() { panel.seen = {}; panel.follow(); } function onLocked() { panel.forget(); } }
    NumberAnimation { id: come; target: flick; property: "opacity"; from: 0.2; to: 1; duration: Theme.calm }
    MouseArea { anchors.fill: parent; onPressed: panel.forceActiveFocus() }
    Keys.onEscapePressed: app.open("")

    Row {
        id: head
        visible: !panel.editing
        z: 1
        anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 10 }
        spacing: 4
        PillButton { visible: !panel.it?.binned; height: 28; glyph: "edit"; text: qsTr("Edit"); onClicked: panel.edit() }
        PillButton { visible: panel.it?.binned ?? false; height: 28; glyph: "restore-from-trash"; text: qsTr("Put back"); onClicked: panel.vault.putBack([panel.shownId]) }
        GlyphButton { glyph: "more-horiz"; label: qsTr("More"); onClicked: panel.app.menu(panel.it, mapToItem(null, 0, height + 2)) }
        GlyphButton { glyph: "close"; label: qsTr("Close"); onClicked: panel.app.open("") }
    }
    Text { visible: !panel.editing; anchors { left: parent.left; leftMargin: 18; right: head.left; rightMargin: 8; verticalCenter: head.verticalCenter } elide: Text.ElideRight; text: panel.it?.place || (panel.it?.binned ? qsTr("Bin") : panel.vault.name); textFormat: Text.PlainText; color: Theme.dim; font.pixelSize: 12 }

    Timer {
        id: clock
        property var now: ({})
        interval: 500
        repeat: true
        running: panel.visible && (panel.it?.hasCode ?? false) && panel.vault.open && panel.app.visible
        function look() { now = panel.it?.hasCode ? panel.vault.code(panel.shownId) : ({}); }
        onTriggered: look()
    }
    Flickable {
        id: flick
        visible: !panel.editing && panel.it !== null
        acceptedButtons: Qt.NoButton
        anchors { fill: parent; topMargin: 50; bottomMargin: 10; leftMargin: 8; rightMargin: 8 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: all.height + 10
        Column {
            id: all
            width: flick.width
            spacing: 2
            Item {
                width: parent.width
                height: Math.max(48, name.height) + 14
                Avatar { x: 12; size: 48; name: panel.it?.title ?? ""; image: panel.it?.image ?? ""; icon: panel.it?.icon ?? 0 }
                Column {
                    id: name
                    x: 74
                    y: Math.max(0, (48 - height) / 2)
                    width: parent.width - 84
                    spacing: 3
                    Text { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; text: panel.it?.title || qsTr("Without a title"); textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
                    Text { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; text: panel.it?.concern ?? ""; textFormat: Text.PlainText; color: Theme.warning; font.pixelSize: 12 }
                }
            }
            Field { visible: (panel.it?.username ?? "") !== ""; label: qsTr("Username"); value: panel.it?.username ?? ""; onCopied: panel.app.copy(panel.it, "UserName") }
            Field {
                visible: panel.it?.hasPassword ?? false
                label: qsTr("Password")
                hidden: true
                shown: panel.seen["Password"] ?? ""
                onCopied: panel.app.copy(panel.it, "Password")
                onEyed: panel.toggle("Password")
                Row {
                    rightPadding: 6
                    spacing: 5
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; antialiasing: true; color: force.color }
                    Text { id: force; text: Say.level(panel.it?.level ?? 0); color: Say.tint(panel.it?.level ?? 0); font.pixelSize: 11 }
                }
            }
            Rectangle { // the one-time code
                visible: panel.it?.hasCode ?? false
                width: parent.width
                height: 62
                radius: 13
                color: touch.containsMouse ? Theme.hover : "transparent"
                activeFocusOnTab: true
                border.width: activeFocus ? 2 : 0
                border.color: Theme.accent
                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Copy code")
                Accessible.onPressAction: panel.app.copy(panel.it, "code")
                Keys.onReturnPressed: panel.app.copy(panel.it, "code")
                MouseArea { id: touch; anchors.fill: parent; hoverEnabled: true; onClicked: panel.app.copy(panel.it, "code") }
                Column {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text { text: qsTr("One-time code"); color: Theme.dim; font.pixelSize: 11 }
                    Text { text: clock.now.code ? Say.code(clock.now.code) : "—"; color: Theme.accent; font.pixelSize: 24; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }); Accessible.ignored: true }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: clock.now.left ?? ""; color: Theme.dim; font.pixelSize: 11; font.features: ({ "tnum": 1 }) }
                    Ring { anchors.verticalCenter: parent.verticalCenter; share: (clock.now.left ?? 0) / (clock.now.step ?? 30); tint: (clock.now.left ?? 9) <= 5 ? Theme.warning : Theme.accent }
                    GlyphButton { activeFocusOnTab: false; glyph: "content-copy"; size: 16; label: qsTr("Copy"); onClicked: panel.app.copy(panel.it, "code") }
                }
            }
            Field { visible: (panel.it?.url ?? "") !== ""; label: qsTr("Website"); value: panel.it?.host ?? ""; link: panel.shownId !== "" && panel.vault.webAddress(panel.shownId) !== ""; onCopied: panel.app.copy(panel.it, "URL"); onFollowed: panel.app.follow(panel.shownId) }
            Repeater {
                model: panel.it?.attributes ?? []
                Field { required property var modelData; label: modelData.name; value: modelData.value.replace(/\n/g, " "); hidden: modelData.hidden; shown: panel.seen[modelData.name] ?? ""; onCopied: panel.app.copy(panel.it, modelData.name); onEyed: panel.toggle(modelData.name) }
            }
            Column {
                visible: (panel.it?.notes ?? "") !== ""
                width: parent.width
                topPadding: 8
                bottomPadding: 6
                spacing: 5
                Text { x: 12; text: qsTr("Notes"); color: Theme.dim; font.pixelSize: 11 }
                TextEdit { x: 12; width: parent.width - 24; readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; text: panel.it?.notes ?? ""; color: Theme.text; selectionColor: Qt.alpha(Theme.accent, 0.5); font.pixelSize: 13 }
            }
            Flow {
                visible: (panel.it?.tags.length ?? 0) > 0 || (panel.it?.expires ?? "") !== ""
                x: 10
                width: parent.width - 20
                topPadding: 8
                bottomPadding: 6
                spacing: 6
                Chip { visible: (panel.it?.expires ?? "") !== ""; glyph: "event"; set: true; tint: panel.it?.expired ? Theme.danger : Theme.accent; text: !panel.it?.expires ? "" : (panel.it.expired ? qsTr("Expired on %1") : qsTr("Expires on %1")).arg(Say.day(Say.date(panel.it.expires))) }
                Repeater { model: panel.it?.tags ?? []; Chip { required property string modelData; glyph: "label"; set: true; tint: Theme.accent; text: modelData; onClicked: panel.app.go("tag", modelData) } }
            }
            Item { // the files
                width: parent.width
                height: 34
                Text { x: 12; anchors { bottom: parent.bottom; bottomMargin: 7 } text: qsTr("Attachments"); color: Theme.dim; font.pixelSize: 11 }
                GlyphButton { visible: !panel.it?.binned; anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom } glyph: "add"; label: qsTr("Attach a file"); onClicked: files.open() }
            }
            Repeater {
                model: panel.it?.attachments ?? []
                Rectangle {
                    id: file
                    required property var modelData
                    width: parent.width
                    height: 38
                    radius: 11
                    color: over.hovered ? Theme.hover : "transparent"
                    HoverHandler { id: over }
                    Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "description"; size: 17; color: Theme.dim }
                    Text { x: 38; width: parent.width - x - size.width - 78; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: file.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 13 }
                    Text { id: size; anchors { right: parent.right; rightMargin: 70; verticalCenter: parent.verticalCenter } text: file.modelData.size; color: Theme.dim; font.pixelSize: 11 }
                    Row {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        GlyphButton { glyph: "download"; label: qsTr("Save a copy"); onClicked: { out.name = file.modelData.name; out.selectedFile = out.currentFolder + "/" + encodeURIComponent(file.modelData.name); out.open(); } }
                        GlyphButton { visible: !panel.it?.binned; glyph: "close"; size: 15; label: qsTr("Remove"); onClicked: panel.app.detach(panel.shownId, file.modelData.name) }
                    }
                }
            }
            Text { visible: (panel.it?.attachments.length ?? 0) === 0; x: 12; bottomPadding: 6; text: qsTr("None. Files can be dropped here."); color: Theme.faint; font.pixelSize: 12 }
            Rectangle { // the history
                id: before
                readonly property int count: panel.it?.history.length ?? 0
                visible: count > 0
                width: parent.width
                height: 38
                radius: 11
                color: open.containsMouse ? Theme.hover : "transparent"
                activeFocusOnTab: true
                border.width: activeFocus ? 2 : 0
                border.color: Theme.accent
                Accessible.role: Accessible.Button
                Accessible.name: title.text
                Accessible.onPressAction: panel.past = !panel.past
                Keys.onReturnPressed: panel.past = !panel.past
                Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "history"; size: 17; color: Theme.dim }
                Text { id: title; x: 38; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Earlier versions: %1").arg(before.count); color: Theme.text; font.pixelSize: 13 }
                Glyph { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } name: "keyboard-arrow-down"; size: 17; color: Theme.dim; rotation: panel.past ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Theme.calm; easing.type: Easing.OutCubic } } }
                MouseArea { id: open; anchors.fill: parent; hoverEnabled: true; onClicked: panel.past = !panel.past }
            }
            Repeater {
                model: panel.past ? panel.it?.history ?? [] : []
                Rectangle {
                    id: version
                    required property var modelData
                    width: parent.width
                    height: 44
                    radius: 11
                    color: near.hovered ? Theme.hover : "transparent"
                    HoverHandler { id: near }
                    Column {
                        x: 38
                        width: parent.width - 108
                        anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; elide: Text.ElideRight; text: Say.moment(version.modelData.date); color: Theme.text; font.pixelSize: 13 }
                        Text { width: parent.width; elide: Text.ElideRight; text: version.modelData.changed; color: Theme.dim; font.pixelSize: 11 }
                    }
                    Row {
                        visible: !panel.it?.binned
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        GlyphButton { glyph: "undo"; label: qsTr("Go back to this one"); onClicked: { panel.vault.revert(panel.shownId, version.modelData.index); panel.app.toast(qsTr("Back to how it was on %1").arg(Say.day(version.modelData.date)), "history"); } }
                        GlyphButton { glyph: "delete"; size: 15; label: qsTr("Delete this version"); onClicked: panel.app.forget(panel.shownId, version.modelData.index) }
                    }
                }
            }
            Text { x: 12; topPadding: 10; width: parent.width - 24; wrapMode: Text.Wrap; text: panel.it ? qsTr("Changed on %1. Created on %2.").arg(Say.day(panel.it.modified)).arg(Say.day(panel.it.created)) : ""; color: Theme.faint; font.pixelSize: 11 }
        }
    }
    Thumb { list: flick }
    Editor { id: editor; anchors.fill: parent; app: panel.app }
    DropArea {
        id: dropped
        anchors.fill: parent
        enabled: !panel.editing && panel.shownId !== "" && !panel.it?.binned
        keys: ["text/uri-list"]
        onDropped: drop => panel.vault.attach(panel.shownId, drop.urls)
        Rectangle { visible: dropped.containsDrag; anchors.fill: parent; radius: 18; color: Qt.alpha(Theme.accent, 0.16); border.width: 2; border.color: Theme.accent }
    }
    FileDialog { id: files; title: qsTr("Attach a file"); fileMode: FileDialog.OpenFiles; onAccepted: panel.vault.attach(panel.shownId, selectedFiles) }
    FileDialog {
        id: out
        property string name
        title: qsTr("Save a copy")
        fileMode: FileDialog.SaveFile
        onAccepted: { const problem = panel.vault.exportAttachment(panel.shownId, name, selectedFile); panel.app.toast(problem || qsTr("Saved, without encryption"), problem ? "error" : "check-circle"); }
    }
}
