// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton
import QtQuick

// Dates, strengths and secrets in words and colors.
QtObject {
    function iso(date) { return Qt.formatDate(date, "yyyy-MM-dd"); }
    function date(text) { // "2026-12-23", at midnight of here
        const [y, m, d] = text.split("-").map(Number);
        return new Date(y, m - 1, d);
    }
    function day(when) {
        const year = when.getFullYear() !== new Date().getFullYear();
        return when.getDate() + " " + when.toLocaleDateString(Qt.locale(), "MMM").replace(".", "") + (year ? " " + when.getFullYear() : "");
    }
    function moment(when) { return day(when) + ", " + when.toLocaleTimeString(Qt.locale(), Locale.ShortFormat); }
    function level(value) { return [qsTr("Very weak"), qsTr("Poor"), qsTr("Weak"), qsTr("Good"), qsTr("Excellent")][value]; }
    function tint(value) { return [Theme.danger, Theme.danger, Theme.warning, Theme.good, Theme.good][value]; }
    function code(text) { // in two halves, as it is read
        const half = Math.ceil(text.length / 2);
        return text.length > 4 ? text.slice(0, half) + " " + text.slice(half) : text;
    }
    function colored(secret) { // digits and symbols apart from letters
        const safe = { "&": "&amp;", "<": "&lt;", ">": "&gt;", " ": "&nbsp;" };
        const digit = Theme.accent, sign = Theme.warning;
        let out = "";
        for (const c of secret) {
            const it = safe[c] ?? c;
            out += /[0-9]/.test(c) ? `<font color="${digit}">${it}</font>` : /[\p{L}\s]/u.test(c) ? it : `<font color="${sign}">${it}</font>`;
        }
        return out;
    }
    function hue(text) { // the same one for the same name
        let sum = 7;
        for (const c of text.toLowerCase())
            sum = (sum * 31 + c.codePointAt(0)) % 100003;
        return ["#4180ff", "#8b5cf6", "#d9468f", "#e0532f", "#d08700", "#2f9e44", "#0f9b9b", "#5f6b7a"][sum % 8];
    }
    // the icons of KeePass that have a drawing here
    function drawing(icon) {
        return ({ 1: "public", 3: "dns", 4: "description", 7: "description", 9: "badge", 11: "photo-camera", 19: "mail", 25: "mail", 27: "database", 30: "terminal", 32: "apps", 34: "settings", 48: "folder", 52: "lock", 58: "key", 60: "house", 61: "star", 62: "terminal", 66: "savings", 67: "badge", 68: "computer" })[icon] ?? "";
    }
}
