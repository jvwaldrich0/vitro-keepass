// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// How hard a password is to guess.
Item {
    id: bar
    property int level: 0
    property int bits: 0
    property bool shown: bits > 0
    implicitHeight: 16
    opacity: shown ? 1 : 0.4
    Accessible.role: Accessible.StaticText
    Accessible.name: words.text
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Repeater {
            model: 5
            Rectangle {
                required property int index
                width: (bar.width - words.width - 10 - 16) / 5
                height: 4
                radius: 2
                color: bar.shown && index <= bar.level ? Say.tint(bar.level) : Theme.line
                Behavior on color { ColorAnimation { duration: Theme.calm } }
            }
        }
    }
    Text { id: words; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: bar.shown ? qsTr("%1, %2 bits").arg(Say.level(bar.level)).arg(bar.bits) : qsTr("No password"); color: bar.shown ? Say.tint(bar.level) : Theme.dim; font.pixelSize: 11 }
}
