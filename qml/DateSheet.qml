// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The day when an entry expires.
Sheet {
    id: sheet
    property string date
    property date month: new Date()
    property var done: null
    cardWidth: 348
    light: true
    glyph: "event"
    title: date ? Say.day(Say.date(date)) : qsTr("Never expires")
    function show(date, done) {
        sheet.date = date;
        month = date ? Say.date(date) : new Date();
        sheet.done = done;
        open = true;
    }
    function choose(day) { date = day; if (day) month = Say.date(day); }
    function ahead(months) { const now = new Date(); return Say.iso(new Date(now.getFullYear(), now.getMonth() + months, now.getDate())); }
    function save() { open = false; done(date); }
    onAccepted: save()
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: [{ name: qsTr("Never"), months: 0 }, { name: qsTr("3 months"), months: 3 }, { name: qsTr("6 months"), months: 6 }, { name: qsTr("1 year"), months: 12 }]
            Chip { required property var modelData; readonly property string day: modelData.months ? sheet.ahead(modelData.months) : ""; text: modelData.name; set: sheet.date === day; tint: Theme.accent; onClicked: sheet.choose(day) }
        }
    }
    Item {
        width: parent.width
        height: 28
        GlyphButton { glyph: "chevron-left"; label: qsTr("Previous month"); onClicked: sheet.month = new Date(sheet.month.getFullYear(), sheet.month.getMonth() - 1, 1) }
        Text { anchors.centerIn: parent; text: sheet.month.toLocaleDateString(Qt.locale(), "MMMM yyyy").replace(/^./, c => c.toUpperCase()); color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
        GlyphButton { anchors.right: parent.right; glyph: "chevron-right"; label: qsTr("Next month"); onClicked: sheet.month = new Date(sheet.month.getFullYear(), sheet.month.getMonth() + 1, 1) }
    }
    Grid {
        id: grid
        readonly property int start: Qt.locale().firstDayOfWeek % 7
        readonly property var first: { const f = new Date(sheet.month.getFullYear(), sheet.month.getMonth(), 1); return new Date(f.getFullYear(), f.getMonth(), 1 - (f.getDay() - start + 7) % 7); }
        readonly property real cell: width / 7
        width: parent.width
        columns: 7
        Repeater {
            model: 7
            Text { required property int index; width: grid.cell; height: 22; horizontalAlignment: Text.AlignHCenter; text: Qt.locale().dayName((grid.start + index) % 7, Locale.NarrowFormat).toUpperCase(); color: Theme.faint; font.pixelSize: 11 }
        }
        Repeater {
            model: 42
            Item {
                id: day
                required property int index
                readonly property var when: new Date(grid.first.getFullYear(), grid.first.getMonth(), grid.first.getDate() + index)
                readonly property string iso: Say.iso(when)
                readonly property bool on: iso === sheet.date
                width: grid.cell
                height: 32
                Accessible.role: Accessible.Button
                Accessible.name: when.toLocaleDateString(Qt.locale(), Locale.LongFormat)
                Accessible.onPressAction: sheet.choose(iso)
                Rectangle { anchors.centerIn: parent; width: 30; height: 30; radius: 15; antialiasing: true; color: day.on ? Theme.accent : area.containsMouse ? Theme.hover : "transparent"; border.width: day.iso === Say.iso(new Date()) && !day.on ? 1.5 : 0; border.color: Theme.accent }
                Text { anchors.centerIn: parent; text: day.when.getDate(); color: day.on ? "#ffffff" : day.when.getMonth() !== sheet.month.getMonth() ? Theme.faint : Theme.text; font.pixelSize: 13; font.features: ({ "tnum": 1 }) }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: sheet.choose(day.iso) }
            }
        }
    }
    buttons: [
        PillButton { text: qsTr("Cancel"); onClicked: sheet.dismiss() },
        PillButton { primary: true; text: qsTr("Done"); onClicked: sheet.save() }
    ]
}
