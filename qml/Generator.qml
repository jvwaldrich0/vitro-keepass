// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// A new password, of letters or of words.
Sheet {
    id: sheet
    required property var app
    property var use: null // who asked for it
    property string word
    property bool words: false
    property int length: 20
    property int count: 6
    property var kit: ({ upper: true, lower: true, numbers: true, symbols: true, clear: true, capitals: false })
    readonly property var force: app.vault.strength(word)
    glyph: "casino"
    light: true
    title: qsTr("Generate a password")
    onOpenChanged: if (!open) word = ""
    onAccepted: take()
    function show(use) { sheet.use = use ?? null; open = true; roll(); }
    function roll() { word = app.vault.generate(Object.assign({ words: words, length: length, count: count }, sheet.kit)); }
    function flip(name) {
        const next = Object.assign({}, sheet.kit, { [name]: !sheet.kit[name] });
        if (words || next.upper || next.lower || next.numbers || next.symbols)
            sheet.kit = next;
        roll();
    }
    function take() {
        const chosen = word, use = sheet.use;
        open = false;
        use ? use(chosen) : app.control.copyText(chosen, qsTr("New password"));
    }
    Rectangle {
        width: parent.width
        height: Math.max(64, secret.height + 28)
        radius: 14
        color: Theme.field
        border.color: Theme.line
        Text { id: secret; x: 14; width: parent.width - 58; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.WrapAnywhere; horizontalAlignment: Text.AlignHCenter; text: Say.colored(sheet.word); textFormat: Text.StyledText; color: Theme.text; font.family: "monospace"; font.pixelSize: 16; Accessible.ignored: true }
        GlyphButton { anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } glyph: "refresh"; label: qsTr("Another one"); onClicked: { spin.restart(); sheet.roll(); } NumberAnimation on rotation { id: spin; running: false; from: 0; to: 360; duration: Theme.slow * 1.5; easing.type: Easing.OutCubic } }
    }
    Strength { x: 4; width: parent.width - 8; level: sheet.force.level; bits: sheet.force.bits }
    Row {
        spacing: 6
        Chip { text: qsTr("Letters"); set: !sheet.words; tint: Theme.accent; onClicked: { sheet.words = false; sheet.roll(); } }
        Chip { text: qsTr("Words"); set: sheet.words; tint: Theme.accent; onClicked: { sheet.words = true; sheet.roll(); } }
    }
    Item {
        width: parent.width
        height: 28
        Text { id: size; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 104; text: sheet.words ? qsTr("%1 words").arg(sheet.count) : qsTr("%1 characters").arg(sheet.length); color: Theme.text; font.pixelSize: 13; font.features: ({ "tnum": 1 }) }
        Slide {
            anchors { left: size.right; right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            label: size.text
            live: true
            value: sheet.words ? (sheet.count - 3) / 9 : (sheet.length - 8) / 56
            onMoved: at => { sheet.words ? sheet.count = Math.round(3 + at * 9) : sheet.length = Math.round(8 + at * 56); sheet.roll(); }
        }
    }
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: sheet.words ? [["capitals", qsTr("Capitals")]] : [["upper", "A–Z"], ["lower", "a–z"], ["numbers", "0–9"], ["symbols", "#$&"], ["clear", qsTr("No look-alikes")]]
            Chip { required property var modelData; glyph: set ? "check" : ""; set: sheet.kit[modelData[0]]; tint: Theme.accent; text: modelData[1]; onClicked: sheet.flip(modelData[0]) }
        }
    }
    buttons: [
        PillButton { text: qsTr("Cancel"); onClicked: sheet.dismiss() },
        PillButton { primary: true; glyph: sheet.use ? "check" : "content-copy"; text: sheet.use ? qsTr("Use this one") : qsTr("Copy"); onClicked: sheet.take() }
    ]
}
