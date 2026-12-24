// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Asks before something that can't be undone.
Sheet {
    id: sheet
    property string text
    property string yes
    property var done: null
    property bool asks: false // for a word instead of a yes
    cardWidth: 400
    light: true
    glyph: asks ? "edit" : "warning"
    tint: asks ? Theme.accent : Theme.warning
    first: asks ? word.input : null
    function enter(title, done, before, yes) {
        show(title, "", yes ?? qsTr("Add"), () => done(word.text));
        asks = true;
        word.text = before ?? "";
        word.input.forceActiveFocus();
    }
    onAccepted: if (asks) answer()
    function answer() { sheet.open = false; sheet.done(); }
    function show(title, text, yes, done) {
        asks = false;
        sheet.title = title;
        sheet.text = text;
        sheet.yes = yes;
        sheet.done = done;
        open = true;
    }
    TextBox { id: word; visible: sheet.asks; width: parent.width; atRight: false; onAccepted: sheet.answer() }
    Text {
        visible: !sheet.asks
        width: parent.width
        wrapMode: Text.Wrap
        lineHeight: 1.12
        text: sheet.text
        textFormat: Text.PlainText
        color: Theme.text
        font.pixelSize: 13
    }
    buttons: [
        PillButton { text: qsTr("Cancel"); onClicked: sheet.dismiss() },
        PillButton { text: sheet.yes; primary: true; danger: !sheet.asks; onClicked: sheet.answer() }
    ]
}
