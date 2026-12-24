// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The fields of an entry, to write in them. Nothing changes until it is saved, or the vault locks by itself.
Item {
    id: editor
    required property var app
    readonly property var vault: app.vault
    property bool open: false
    property string entry // its id, or nothing for a new one
    property string group
    property string expires
    property bool hadCode: false
    property bool keepCode: false
    property string problem
    property string before // to tell whether something was changed
    readonly property bool changed: open && before !== snapshot()
    readonly property var force: vault.strength(password.text)
    visible: open
    enabled: open

    ListModel { id: extra } // name, was, value, hidden, known (whether the value was read), shown

    function show(it) {
        entry = it?.id ?? "";
        group = it?.group ?? (app.kind === "group" ? app.key : vault.root);
        title.text = it?.title ?? "";
        user.text = it?.rawUsername ?? "";
        password.text = it ? vault.reveal(it.id, "Password", true) : "";
        password.shown = false;
        url.text = it?.url ?? "";
        notes.text = it?.notes ?? "";
        tags.text = it ? it.tags.join(", ") : app.kind === "tag" ? app.key : "";
        expires = it?.expires ?? "";
        hadCode = keepCode = it?.hasCode ?? false;
        code.text = "";
        problem = "";
        extra.clear();
        for (const a of it?.attributes ?? [])
            extra.append({ name: a.name, was: a.name, value: a.value, hidden: a.hidden, known: !a.hidden });
        flick.contentY = 0;
        before = snapshot();
        open = true;
        (it ? password : title).input.forceActiveFocus();
    }
    function snapshot() {
        const rest = [];
        for (let i = 0; i < extra.count; ++i) {
            const a = extra.get(i);
            rest.push([a.name, a.was, a.value, a.hidden, a.known]);
        }
        return JSON.stringify([title.text, user.text, password.text, url.text, notes.text, tags.text, group, expires, keepCode, code.text, rest]);
    }
    function clean() { // no secret stays in a field that nobody sees
        open = false;
        password.text = code.text = before = notes.text = "";
        extra.clear();
    }
    function save() {
        const wrong = vault.checkCode(code.text);
        if (wrong) {
            problem = wrong;
            return false;
        }
        const fields = { title: title.text.trim(), username: user.text, password: password.text, url: url.text.trim(), notes: notes.text, tags: tags.text.split(/[,;]/).map(t => t.trim()).filter(t => t), group: group, expires: expires };
        if (!keepCode && (hadCode || code.text.trim()))
            fields.otp = code.text;
        fields.attributes = [];
        for (let i = 0; i < extra.count; ++i) {
            const a = extra.get(i), one = { name: a.name, was: a.was, hidden: a.hidden };
            if (a.known)
                one.value = a.value;
            fields.attributes.push(one);
        }
        const fresh = entry === "", id = vault.save(entry, fields);
        clean();
        if (fresh)
            app.open(id);
        return true;
    }
    function setPassword(word) { password.text = word; password.shown = true; }
    function rescue() { // the vault is about to lock
        if (!changed)
            return clean();
        if (vault.checkCode(code.text))
            code.text = "";
        save();
    }
    function cancel() {
        const fresh = entry === "";
        clean();
        if (fresh)
            app.open("");
        else
            parent.forceActiveFocus();
    }
    Keys.onEscapePressed: changed ? app.confirmDrop(cancel) : cancel()

    component Name: Text { x: 4; topPadding: 4; color: Theme.dim; font.pixelSize: 11 }

    Text { anchors { left: parent.left; leftMargin: 18; verticalCenter: head.verticalCenter } text: editor.entry ? qsTr("Edit") : qsTr("New entry"); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
    Row {
        id: head
        anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 10 }
        spacing: 6
        PillButton { height: 28; text: qsTr("Cancel"); onClicked: editor.cancel() }
        PillButton { height: 28; primary: true; glyph: "check"; text: qsTr("Save"); onClicked: editor.save() }
    }
    Flickable {
        id: flick
        acceptedButtons: Qt.NoButton
        anchors { fill: parent; topMargin: 50; bottomMargin: 10; leftMargin: 14; rightMargin: 14 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: all.height + 10
        function reach(item) { // what has the keyboard is seen
            const y = item.mapToItem(contentItem, 0, 0).y;
            if (y < contentY)
                contentY = Math.max(0, y - 20);
            else if (y + item.height > contentY + height)
                contentY = Math.min(contentHeight - height, y + item.height - height + 20);
        }
        Connections { target: editor.app; function onActiveFocusItemChanged() { const at = editor.app.activeFocusItem; for (let p = at; editor.open && p; p = p.parent) if (p === all) { flick.reach(at); break; } } }
        Column {
            id: all
            width: flick.width - 6 // beside the bar
            spacing: 5
            TextBox { id: title; width: parent.width; atRight: false; hint: qsTr("Title"); input.font.weight: Font.DemiBold; onAccepted: user.input.forceActiveFocus() }
            Name { text: qsTr("Username") }
            TextBox { id: user; width: parent.width; atRight: false; onAccepted: password.input.forceActiveFocus() }
            Name { text: qsTr("Password") }
            SecretBox {
                id: password
                width: parent.width
                room: 56
                onAccepted: editor.save()
                GlyphButton { anchors { right: parent.right; rightMargin: 35; verticalCenter: parent.verticalCenter } glyph: "casino"; label: qsTr("Generate"); onClicked: editor.app.generate(editor.setPassword) }
            }
            Strength { x: 4; width: parent.width - 8; level: editor.force.level; bits: editor.force.bits }
            Name { text: qsTr("Website") }
            TextBox { id: url; width: parent.width; atRight: false; hint: "https://" }
            Name { text: qsTr("One-time codes") }
            Chip { visible: editor.keepCode; glyph: "schedule"; set: true; tint: Theme.accent; text: qsTr("Configured"); removable: true; onRemoved: { editor.keepCode = false; code.input.forceActiveFocus(); } }
            SecretBox { id: code; visible: !editor.keepCode; width: parent.width; hint: qsTr("Secret or otpauth:// address"); onEdited: editor.problem = "" }
            Text { visible: text !== ""; x: 4; width: parent.width - 8; wrapMode: Text.Wrap; text: editor.problem; textFormat: Text.PlainText; color: Theme.danger; font.pixelSize: 12 }
            Name { text: qsTr("Notes") }
            TextArea { id: notes; width: parent.width; least: 74; most: 260; radius: 12; enterSends: false }
            Name { text: qsTr("Tags, with commas between them") }
            TextBox { id: tags; width: parent.width; atRight: false }
            Flow {
                width: parent.width
                topPadding: 8
                spacing: 6
                Chip { glyph: "folder"; text: editor.vault.groups.find(g => g.id === editor.group)?.name ?? qsTr("No group"); onClicked: editor.app.pickGroup(editor.group, mapToItem(null, 0, height + 4), id => editor.group = id) }
                Chip { glyph: "event"; set: editor.expires !== ""; tint: Theme.accent; text: set ? qsTr("Expires on %1").arg(Say.day(Say.date(editor.expires))) : qsTr("Never expires"); removable: set; onRemoved: editor.expires = ""; onClicked: editor.app.pickDate(editor.expires, day => editor.expires = day) }
            }
            Repeater {
                model: extra
                Column {
                    id: one
                    required property int index
                    required property var model
                    width: all.width
                    topPadding: 8
                    spacing: 5
                    TextBox { width: parent.width; atRight: false; room: 28; hint: qsTr("Name of the field"); input.text: one.model.name; onEdited: one.model.name = text; GlyphButton { anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter } glyph: "close"; size: 15; label: qsTr("Remove"); onClicked: extra.remove(one.index) } }
                    SecretBox {
                        width: parent.width
                        hint: one.model.known ? qsTr("Value") : "••••••••••••"
                        secret: one.model.hidden && !shown
                        input.text: one.model.value
                        room: 56
                        eye: one.model.hidden
                        onShownChanged: if (shown && !one.model.known) { one.model.value = editor.vault.reveal(editor.entry, one.model.was, true); one.model.known = true; }
                        onEdited: { one.model.known = true; one.model.value = text; }
                        GlyphButton { anchors { right: parent.right; rightMargin: one.model.hidden ? 35 : 7; verticalCenter: parent.verticalCenter } glyph: one.model.hidden ? "lock" : "lock-open"; active: one.model.hidden; size: 16; label: one.model.hidden ? qsTr("It is a secret") : qsTr("It isn't a secret"); onClicked: { if (!one.model.known) { one.model.value = editor.vault.reveal(editor.entry, one.model.was, true); one.model.known = true; } one.model.hidden = !one.model.hidden; } }
                    }
                }
            }
            PillButton { glyph: "add"; text: qsTr("Another field"); onClicked: extra.append({ name: "", was: "", value: "", hidden: false, known: true }) }
        }
    }
    Thumb { list: flick; visible: editor.open && share < 0.999 }
}
