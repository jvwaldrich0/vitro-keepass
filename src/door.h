// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "app.h"

#include <QVariantMap>

// What other programs of the session, like Dynamic Island, may ask. No secret goes through here in any direction:
// they find an entry by its name, and it is this program that copies.
class Door : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.jvwaldrich0.VitroKeepass")

public:
    Door(Vault *vault, Clip *clip, App *app, QObject *parent = nullptr);
    bool claim(); // false when there is already one, or no bus

public Q_SLOTS:
    Q_SCRIPTABLE QVariantMap State() const; // {open, allowed, name, left (seconds until the clipboard is cleared), seconds}
    Q_SCRIPTABLE QString Search(const QString &words) const; // [{id, title, username, place, code, password}] in JSON. Without words, the last ones that were copied
    Q_SCRIPTABLE bool Copy(const QString &id, const QString &what); // password, username or code
    Q_SCRIPTABLE void Lock();
    Q_SCRIPTABLE void Show(const QString &page); // the window. "island" is where the person allows this
    Q_SCRIPTABLE void Open(const QString &path); // asks for its password

Q_SIGNALS:
    Q_SCRIPTABLE void Changed();
    Q_SCRIPTABLE void Cleared(); // the clipboard
    void asked(const QString &page, const QString &path);

private:
    bool allowed() const { return m_vault->isOpen() && m_app->island(); }

    Vault *m_vault;
    Clip *m_clip;
    App *m_app;
    QStringList m_last;
};
