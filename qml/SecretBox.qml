// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Where a password is typed.
TextBox {
    id: box
    property bool shown: false
    property bool eye: true
    secret: !shown
    fixed: true
    atRight: false
    room: eye ? 28 : 0
    input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
    GlyphButton {
        visible: box.eye
        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
        glyph: box.shown ? "visibility-off" : "visibility"
        label: box.shown ? qsTr("Hide") : qsTr("Show")
        onClicked: box.shown = !box.shown
    }
}
