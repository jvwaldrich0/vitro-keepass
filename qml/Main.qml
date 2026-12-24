// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window

Window {
    id: window
    required property var vault
    required property var clip
    required property var control
    readonly property bool filled: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property bool compact: width < 700 // the groups and the open one take turns
    readonly property int sideWidth: compact || !vault.open ? 0 : 226
    readonly property bool sheetOpen: [ask, dates, generator, preferences, fresh, keys, picker].some(s => s.open)
    readonly property bool usable: vault.open && !sheetOpen
    readonly property bool creating: fresh.open

    property string page: "all" // all, codes, attention, group, tag or bin
    property string pageKey
    readonly property string words: finder.text.trim()
    readonly property string kind: words ? "search" : page
    readonly property string key: words ? words : pageKey
    property bool inside: true // in a compact window, whether the list is what is seen
    property string opened // the id of the open entry
    property var dragged: null
    property point dragPoint
    property bool ending: false
    property real turned: inside ? 1 : 0 // in a compact window, from the groups to the list
    Behavior on turned { NumberAnimation { duration: Theme.calm; easing.type: Easing.OutCubic } }

    readonly property string name: kind === "group" ? vault.groups.find(g => g.id === key)?.name ?? qsTr("Group") : kind === "tag" ? key : ({ all: qsTr("Everything"), codes: qsTr("One-time codes"), attention: qsTr("Needs attention"), bin: qsTr("Bin"), search: qsTr("Search") })[kind]

    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: "Vitro KeePass" // not the vault nor the entry: every program can read it
    width: 1080
    height: 720
    minimumWidth: 380
    minimumHeight: 480

    function come(page, path) {
        show();
        raise();
        requestActivate();
        if (path) {
            if (vault.open && vault.path !== path)
                vault.lock();
            if (!vault.open)
                door.choose(path, "");
        }
        if (page === "island")
            preferences.open = true;
        else if (!vault.open)
            door.ready();
    }
    function open(id) {
        if (details.editor.open) {
            if (details.editor.entry === id)
                return;
            if (details.editor.changed)
                return confirmDrop(() => { details.editor.clean(); opened = id; });
            details.editor.clean();
        }
        opened = id;
    }
    function go(page, key) {
        if (details.editor.changed)
            return confirmDrop(() => { details.editor.clean(); go(page, key); });
        details.editor.clean();
        if (window.page !== page || window.pageKey !== (key ?? "") || words)
            turn.restart();
        opened = "";
        finder.text = "";
        window.page = page;
        window.pageKey = key ?? "";
        inside = true;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        list.forceActiveFocus();
    }
    function search() { inside = true; finder.input.forceActiveFocus(); }
    function toast(text, glyph, action, run) { note.show(text, glyph, action, run); }
    function confirmDrop(run) { ask.show(qsTr("Leave without saving?"), qsTr("What you changed in this entry is lost."), qsTr("Leave"), run); }

    function current() { return opened ? details.it : list.currentIndex >= 0 && list.currentIndex < list.count ? rows.at(list.currentIndex) : null; }
    function copy(item, field) {
        if (!item)
            return;
        const names = { Password: qsTr("Password of %1"), UserName: qsTr("Username of %1"), code: qsTr("Code of %1"), URL: qsTr("Address of %1") };
        if (!control.copy(item.id, field, (names[field] ?? field.replace(/%/g, "") + " (%1)").arg(item.title || qsTr("Without a title"))))
            toast(field === "code" ? qsTr("This entry has no one-time codes") : qsTr("There is nothing to copy"), "error");
    }
    function follow(id) {
        const address = vault.webAddress(id);
        if (!address || !control.browse(address))
            toast(qsTr("Only http and https addresses are opened"), "error");
    }
    function add() {
        if (page === "bin" || page === "attention" || words)
            go("all");
        if (details.editor.changed)
            return confirmDrop(() => { details.editor.clean(); add(); });
        inside = true;
        opened = "";
        details.editor.show(null);
    }
    function edit(item) {
        if (!item)
            return;
        open(item.id);
        details.edit();
    }
    function drop(item) {
        const id = item.id, binned = item.binned ?? page === "bin";
        if (binned)
            return ask.show(qsTr("Delete %1 for good?").arg(item.title), qsTr("Its history and its files go with it, and this can't be undone."), qsTr("Delete"), () => { open(""); vault.remove([id]); });
        details.editor.clean();
        opened = "";
        vault.remove([id]);
        toast(qsTr("In the bin: %1").arg(item.title), "delete", qsTr("Undo"), () => vault.putBack([id]));
    }
    function detach(id, name) { ask.show(qsTr("Remove %1?").arg(name), qsTr("The earlier versions of the entry still have it."), qsTr("Remove"), () => vault.detach(id, name)); }
    function forget(id, index) { ask.show(qsTr("Delete this version?"), qsTr("This can't be undone."), qsTr("Delete"), () => vault.forget(id, index)); }
    function generate(use) { generator.show(use); }
    function pickDate(date, done) { dates.show(date, done); }
    function pick(items, current, at, done) { picker.show(items, current, done, at); }
    function pickGroup(current, at, done, without) {
        const all = [{ name: qsTr("No group"), glyph: "apps", id: vault.root }, ...vault.groups.filter(g => g.id !== without).map(g => ({ name: "    ".repeat(g.depth) + g.name, glyph: "folder", id: g.id }))];
        picker.show(all, all.findIndex(g => g.id === current), i => done(all[i].id), at);
    }
    function menu(item, at) {
        const full = item.hasPassword !== undefined ? item : vault.entry(item.id);
        const all = (full.binned ? [{ name: qsTr("Put back"), glyph: "restore-from-trash", act: () => vault.putBack([item.id]) },
            { name: qsTr("Delete for good"), glyph: "delete", danger: true, line: true, act: () => drop(full) }]
            : [{ name: qsTr("Copy password"), symbol: "Ctrl+C", glyph: "key", off: !full.hasPassword, act: () => copy(full, "Password") },
            { name: qsTr("Copy username"), symbol: "Ctrl+B", glyph: "person", off: !full.username, act: () => copy(full, "UserName") },
            { name: qsTr("Copy code"), symbol: "Ctrl+T", glyph: "schedule", off: !full.hasCode, act: () => copy(full, "code") },
            { name: qsTr("Open the website"), symbol: "Ctrl+U", glyph: "open-in-new", off: !vault.webAddress(item.id), act: () => follow(item.id) },
            { name: qsTr("Edit"), symbol: "Ctrl+E", glyph: "edit", line: true, act: () => edit(full) },
            { name: qsTr("Duplicate"), glyph: "content-copy", act: () => open(vault.duplicate(item.id)) },
            { name: qsTr("Move to a group"), glyph: "drive-file-move", act: () => pickGroup(full.group, at, id => vault.move(item.id, id)) },
            { name: qsTr("Delete"), glyph: "delete", danger: true, line: true, act: () => drop(full) }]);
        picker.show(all, -1, i => all[i].act(), at);
    }
    function newGroup(parent) { ask.enter(qsTr("New group"), name => { const id = vault.addGroup(name, parent); if (id) go("group", id); }); }
    function groupMenu(group, at) {
        const all = [{ name: qsTr("New group inside"), glyph: "create-new-folder", act: () => newGroup(group.id) },
            { name: qsTr("Rename"), glyph: "edit", act: () => ask.enter(qsTr("Rename group"), name => vault.renameGroup(group.id, name), group.name, qsTr("Rename")) },
            { name: qsTr("Move"), glyph: "drive-file-move", act: () => pickGroup(group.parent, at, id => vault.moveGroup(group.id, id), group.id) },
            { name: qsTr("Delete"), glyph: "delete", danger: true, line: true, act: () => ask.show(qsTr("Delete the group %1?").arg(group.name), qsTr("Its entries go to the bin with it."), qsTr("Delete"), () => { if (pageKey === group.id) go("all"); vault.removeGroup(group.id); }) }];
        picker.show(all, -1, i => all[i].act(), at);
    }
    function renameVault() { ask.enter(qsTr("Name of the vault"), name => { if (name.trim()) vault.rename(name); }, vault.name, qsTr("Rename")); }
    function changeKey() { keys.show(control.recent.find(r => r.path === vault.path)?.keyFile ?? ""); }
    function newVault() { fresh.show(); }
    function make(path, name, password, keyFile) { madeWith = keyFile; vault.create(path, name, password, keyFile); }
    property string madeWith
    function dragStart(item, at) { dragged = item; dragTo(at); }
    function dragTo(at) { dragPoint = at; }
    function dragEnd(drops) {
        if (dragged && drops)
            ghost.Drag.drop();
        dragged = null;
    }

    Component.onCompleted: Theme.pace = control.pace
    onClosing: event => {
        if (ending)
            return;
        event.accepted = false;
        if (vault.open && control.background)
            return hide();
        ending = true;
        if (vault.open)
            vault.lock(); // it ends when that is done
        else
            Qt.quit();
    }
    Connections {
        target: window.vault
        function onAboutToLock() { details.editor.rescue(); }
        function onLocked() {
            for (const s of [ask, dates, generator, fresh, keys])
                s.open = false;
            picker.open = false;
            keys.clean();
            finder.text = window.opened = window.pageKey = "";
            window.page = "all";
            window.dragged = null;
            if (window.ending || !window.visible)
                Qt.quit();
        }
        function onOpened() {
            if (window.madeWith) // the one that was just made
                window.control.remember(window.vault.path, window.madeWith);
            window.madeWith = "";
            window.inside = true;
            list.currentIndex = 0;
            list.forceActiveFocus();
        }
        function onFailed(text) { window.ending = false; window.show(); window.toast(text, "error"); }
        function onTold(text) { window.toast(text, "refresh"); }
    }
    Frame { id: frame; window: window; radius: 12 }

    Shortcut { sequences: [StandardKey.Quit, StandardKey.Close]; onActivated: window.close() }
    Shortcut { sequence: "Ctrl+,"; enabled: !window.sheetOpen; onActivated: preferences.open = true }
    Shortcut { sequences: [StandardKey.Open]; enabled: !window.vault.open && !window.sheetOpen; onActivated: door.browse() }
    Shortcut { sequence: "Ctrl+L"; enabled: window.vault.open; onActivated: window.vault.lock() }
    Shortcut { sequences: [StandardKey.Find]; enabled: window.usable; onActivated: window.search() }
    Shortcut { sequences: [StandardKey.New]; enabled: window.usable; onActivated: window.add() }
    Shortcut { sequence: "Ctrl+G"; enabled: window.usable; onActivated: window.generate(details.editor.open ? word => details.editor.setPassword(word) : null) }
    Shortcut { sequence: "Ctrl+E"; enabled: window.usable && !details.editing; onActivated: window.edit(window.current()) }
    Shortcut { sequences: [StandardKey.Save]; enabled: window.usable && details.editing; onActivated: details.editor.save() }
    Shortcut { sequences: [StandardKey.Copy]; enabled: window.usable && !details.editing; onActivated: window.copy(window.current(), "Password") }
    Shortcut { sequence: "Ctrl+B"; enabled: window.usable && !details.editing; onActivated: window.copy(window.current(), "UserName") }
    Shortcut { sequence: "Ctrl+T"; enabled: window.usable && !details.editing; onActivated: window.copy(window.current(), "code") }
    Shortcut { sequence: "Ctrl+U"; enabled: window.usable && !details.editing; onActivated: { const it = window.current(); if (it) window.follow(it.id); } }
    Shortcut { sequence: "Alt+Left"; enabled: window.compact && window.inside && window.usable; onActivated: window.opened ? window.open("") : window.inside = false }
    Repeater {
        model: ["all", "codes", "attention"]
        Item { required property int index; required property string modelData; Shortcut { sequence: "Ctrl+" + (index + 1); enabled: window.usable; onActivated: window.go(modelData) } }
    }

    Rectangle {
        anchors.fill: parent
        radius: window.filled ? 0 : 12
        color: Theme.glass(frame.blur)
        border.width: window.filled ? 0 : 1
        border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.1)
    }
    Rectangle {
        visible: window.sideWidth > 0
        opacity: room.opacity
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: window.filled ? 0 : 1 }
        width: window.sideWidth - 1
        topLeftRadius: window.filled ? 0 : 11
        bottomLeftRadius: topLeftRadius
        color: Theme.sideGlass()
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }
    }
    MouseArea { // any empty spot moves the window
        anchors.fill: parent
        property point from
        onPressed: mouse => { from = Qt.point(mouse.x, mouse.y); if (window.vault.open) list.forceActiveFocus(); }
        onPositionChanged: mouse => {
            if (pressed && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 5)
                window.startSystemMove();
        }
        onDoubleClicked: mouse => {
            if (mouse.y < 48)
                window.filled ? window.showNormal() : window.showMaximized();
        }
    }

    Unlock {
        id: door
        app: window
        anchors.fill: parent
        visible: opacity > 0
        enabled: !window.vault.open
        opacity: window.vault.open ? 0 : 1
        scale: window.vault.open ? 1.04 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    }
    GlyphButton { visible: !window.vault.open; anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 } glyph: "settings"; label: qsTr("Preferences"); onClicked: preferences.open = true }

    Item {
        id: room // what there is with the vault open
        anchors.fill: parent
        visible: window.vault.open
        opacity: window.vault.open ? 1 : 0 // it only fades in: when it locks, everything is out at once
        Behavior on opacity { enabled: window.vault.open; NumberAnimation { duration: Theme.slow } }

        Sidebar {
            visible: !window.compact || window.turned < 1
            enabled: !window.compact || !window.inside
            opacity: window.compact ? 1 - window.turned : 1
            x: window.compact ? -30 * window.turned : 0
            width: window.compact ? parent.width : 226
            height: parent.height
            app: window
        }
        Item {
            id: main
            visible: !window.compact || window.turned > 0
            enabled: !window.compact || window.inside
            opacity: window.compact ? window.turned : 1
            transform: Translate { x: window.compact ? 30 * (1 - window.turned) : 0 }
            anchors { fill: parent; leftMargin: (window.compact ? 0 : 226) + (window.compact ? 12 : 18); rightMargin: window.compact ? 12 : 18; topMargin: 14; bottomMargin: 16 }
            readonly property bool split: width >= 700 // room for the entry beside the list
            readonly property bool showing: window.opened !== "" || details.editing
            property real reveal: showing ? 1 : 0 // of the open entry
            Behavior on reveal { NumberAnimation { duration: Theme.calm; easing.type: Easing.OutCubic } }
            readonly property int whole: split ? Math.min(410, width * 0.5) : width
            readonly property int panel: whole * reveal

            GlyphButton { visible: window.compact; x: 66; y: -6; width: 32; height: 32; size: 20; glyph: "arrow-back"; label: main.showing ? qsTr("Back") : qsTr("Groups"); onClicked: details.editing ? details.editor.changed ? window.confirmDrop(details.editor.cancel) : details.editor.cancel() : window.opened ? window.open("") : window.inside = false }
            Row {
                id: corner
                anchors.right: parent.right
                y: window.compact ? -5 : 1
                spacing: 4
                PillButton { visible: !window.compact; primary: true; height: 30; glyph: "add"; text: qsTr("New entry"); onClicked: window.add() }
                GlyphButton { visible: window.compact; width: 30; height: 30; size: 20; glyph: "add"; label: qsTr("New entry"); onClicked: window.add() }
                Item { visible: !window.compact; width: 4; height: 1 }
                GlyphButton { width: 30; height: 30; glyph: "casino"; label: qsTr("Generate a password"); onClicked: window.generate(null) }
                GlyphButton { width: 30; height: 30; glyph: "settings"; label: qsTr("Preferences"); onClicked: preferences.open = true }
            }
            TextBox {
                id: finder
                visible: main.split || main.reveal < 1
                opacity: main.split ? 1 : 1 - main.reveal
                y: window.compact ? 34 : -3
                width: window.compact ? parent.width : Math.min(420, parent.width - corner.width - 16)
                height: 38
                atRight: false
                hint: qsTr("Search")
                input.leftPadding: 24
                room: text ? 24 : 0
                onEdited: list.currentIndex = 0
                onAccepted: if (list.count) window.open(rows.at(Math.max(0, list.currentIndex)).id)
                Keys.onDownPressed: { list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1); }
                Keys.onUpPressed: list.currentIndex = Math.max(0, list.currentIndex - 1)
                Keys.onEscapePressed: { text = ""; list.forceActiveFocus(); }
                Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 16; color: Theme.dim }
                GlyphButton { visible: finder.text !== ""; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } width: 24; height: 24; size: 15; glyph: "close"; label: qsTr("Clear"); onClicked: { finder.text = ""; finder.input.forceActiveFocus(); } }
            }
            Item {
                id: sheetOfList
                visible: main.split || main.reveal < 1
                enabled: main.split || !main.showing
                opacity: (main.split ? 1 : 1 - main.reveal) * freshness
                property real freshness: 1
                transform: Translate { id: slide }
                ParallelAnimation {
                    id: turn
                    NumberAnimation { target: sheetOfList; property: "freshness"; from: 0.25; to: 1; duration: Theme.calm; easing.type: Easing.OutCubic }
                    NumberAnimation { target: slide; property: "y"; from: 10; to: 0; duration: Theme.calm; easing.type: Easing.OutCubic }
                }
                anchors { fill: parent; rightMargin: main.panel && main.split ? main.panel + 14 : 0; topMargin: window.compact ? 82 : 48 }
                Row {
                    x: 4
                    height: 30
                    spacing: 9
                    Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, sheetOfList.width - 120); elide: Text.ElideRight; text: window.name; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: list.count || ""; color: Theme.faint; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                }
                GlyphButton { visible: window.kind === "group"; anchors.right: parent.right; y: 1; glyph: "more-horiz"; label: qsTr("More"); onClicked: window.groupMenu(window.vault.groups.find(g => g.id === window.key), mapToItem(null, 0, height + 2)) }
                PillButton { visible: window.kind === "bin" && window.vault.counts.bin > 0; anchors.right: parent.right; y: 1; height: 28; text: qsTr("Empty the bin"); onClicked: ask.show(qsTr("Empty the bin?"), qsTr("What is there is deleted for good, with its history and its files."), qsTr("Delete"), () => { window.open(""); window.vault.emptyBin(); }) }
                ListView {
                    id: list
                    anchors { fill: parent; topMargin: 38 }
                    acceptedButtons: Qt.NoButton // else a click while it still moves would only stop it
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 2
                    bottomMargin: 50
                    reuseItems: true
                    highlightMoveDuration: 0
                    activeFocusOnTab: true
                    model: Entries { id: rows; vault: window.vault; kind: window.kind; key: window.key }
                    delegate: Line { width: list.width; app: window }
                    Keys.onReturnPressed: { const it = rows.at(currentIndex); if (it.id) window.open(it.id); }
                    Keys.onEscapePressed: window.words ? finder.text = "" : window.open("")
                    Keys.onDeletePressed: { const it = window.current(); if (it?.id && window.usable) window.drop(it); }
                    Keys.onPressed: event => { // typing searches
                        if (event.text.length === 1 && event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                            finder.text = event.text;
                            finder.input.forceActiveFocus();
                            finder.input.cursorPosition = 1;
                            event.accepted = true;
                        }
                    }
                    onCurrentIndexChanged: if (window.opened && activeFocus && main.split && !details.editing && currentIndex >= 0) window.open(rows.at(currentIndex).id)
                    add: Transition { enabled: !turn.running; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.calm } }
                    displaced: Transition { enabled: !turn.running; NumberAnimation { property: "y"; duration: Theme.calm; easing.type: Easing.OutCubic } NumberAnimation { property: "opacity"; to: 1; duration: Theme.quick } }
                }
                Thumb { list: list }
                Column { // nothing here
                    visible: list.count === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.max(110, parent.height * 0.34)
                    width: Math.min(300, parent.width - 30)
                    spacing: 10
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; size: 40; name: ({ search: "search", codes: "schedule", attention: "shield", bin: "delete" })[window.kind] ?? "key"; color: Theme.faint }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.dim; font.pixelSize: 13; text: ({ search: qsTr("Nothing found"), codes: qsTr("Entries with one-time codes show up here."), attention: qsTr("All good: no weak, repeated or expired password."), bin: qsTr("The bin is empty") })[window.kind] ?? qsTr("No entries here yet") }
                    PillButton { visible: ["all", "group"].includes(window.kind); anchors.horizontalCenter: parent.horizontalCenter; glyph: "add"; text: qsTr("New entry"); onClicked: window.add() }
                }
            }
            Details {
                id: details
                visible: main.reveal > 0
                enabled: main.showing
                opacity: main.reveal
                anchors { top: parent.top; bottom: parent.bottom; topMargin: window.compact ? 34 : 48 }
                x: main.width - width + 40 * (1 - main.reveal)
                width: main.whole
                app: window
            }
        }
    }
    WindowButtons { x: 18; y: 17.5; window: window }

    Rectangle { // the entry that follows the mouse
        id: ghost
        visible: window.dragged !== null
        scale: visible ? 1 : 0.86
        Behavior on scale { NumberAnimation { duration: Theme.calm; easing.type: Easing.OutBack } }
        x: window.dragPoint.x - 24
        y: window.dragPoint.y - 18
        z: 40
        width: Math.min(260, carried.implicitWidth + 52)
        height: 38
        radius: 13
        color: Theme.popup
        border.color: Theme.accent
        Drag.active: visible
        Drag.hotSpot: Qt.point(24, 18)
        Avatar { x: 7; anchors.verticalCenter: parent.verticalCenter; size: 24; name: window.dragged?.title ?? ""; image: window.dragged?.image ?? ""; icon: window.dragged?.icon ?? 0 }
        Text { id: carried; x: 40; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: window.dragged?.title ?? ""; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 13 }
    }

    ClipBar { id: copied; z: 31; clip: window.clip }
    Toast { id: note; z: 30; lift: copied.shown ? 66 : 18 }
    Generator { id: generator; app: window }
    DateSheet { id: dates }
    PreferencesSheet { id: preferences; app: window }
    NewSheet { id: fresh; app: window }
    KeySheet { id: keys; app: window }
    AskSheet { id: ask }
    Picker { id: picker }

    Repeater { // the edges resize the window
        model: window.filled ? [] : [Qt.TopEdge, Qt.BottomEdge, Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge | Qt.LeftEdge, Qt.TopEdge | Qt.RightEdge, Qt.BottomEdge | Qt.LeftEdge, Qt.BottomEdge | Qt.RightEdge]
        MouseArea {
            required property int modelData
            readonly property bool atLeft: modelData & Qt.LeftEdge
            readonly property bool atRight: modelData & Qt.RightEdge
            readonly property bool atTop: modelData & Qt.TopEdge
            readonly property bool atBottom: modelData & Qt.BottomEdge
            readonly property bool corner: (atLeft || atRight) && (atTop || atBottom)
            readonly property int thick: corner ? 10 : 5
            x: atRight ? window.width - thick : atLeft ? 0 : 10
            y: atBottom ? window.height - thick : atTop ? 0 : 10
            width: atLeft || atRight ? thick : window.width - 20
            height: atTop || atBottom ? thick : window.height - 20
            cursorShape: !corner ? (atLeft || atRight ? Qt.SizeHorCursor : Qt.SizeVerCursor) : atLeft === atTop ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
            onPressed: window.startSystemResize(modelData)
        }
    }
}
