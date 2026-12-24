// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "clip.h"
#include "guard.h"
#include "vault.h"

#include <QSettings>
#include <QUrl>

// What the window asks of the program: the preferences, the vaults opened before, and copying.
class App : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("There is one, made by the program")
    Q_PROPERTY(qreal pace READ pace CONSTANT) // of the animations, as set for the desktop: 0 is none
    Q_PROPERTY(QVariantList recent READ recent NOTIFY recentChanged) // {path, name, folder, keyFile, there}
    Q_PROPERTY(int clipSeconds READ clipSeconds WRITE setClipSeconds NOTIFY changed)
    Q_PROPERTY(int lockMinutes READ lockMinutes WRITE setLockMinutes NOTIFY changed) // 0 is never
    Q_PROPERTY(bool lockWithScreen READ lockWithScreen WRITE setLockWithScreen NOTIFY changed)
    Q_PROPERTY(bool background READ background WRITE setBackground NOTIFY changed) // closing the window leaves the vault open
    Q_PROPERTY(bool island READ island WRITE setIsland NOTIFY changed) // other programs may search, and ask for a copy

public:
    App(Vault *vault, Clip *clip, QObject *parent = nullptr);
    static qreal pace();
    QVariantList recent() const;
    int clipSeconds() const { return qBound(5, m_settings.value("clipSeconds", 15).toInt(), 300); }
    int lockMinutes() const { return qBound(0, m_settings.value("lockMinutes", 5).toInt(), 240); }
    bool lockWithScreen() const { return m_settings.value("lockWithScreen", true).toBool(); }
    bool background() const { return m_settings.value("background", false).toBool(); }
    bool island() const { return m_settings.value("island", false).toBool(); }
    void setClipSeconds(int seconds) { set("clipSeconds", seconds); }
    void setLockMinutes(int minutes);
    void setLockWithScreen(bool on);
    void setBackground(bool on) { set("background", on); }
    void setIsland(bool on) { set("island", on); }

    // field is Password, UserName, URL, Notes, code, or the name of another one
    Q_INVOKABLE bool copy(const QString &id, const QString &field, const QString &name);
    Q_INVOKABLE void copyText(const QString &secret, const QString &name); // one that was just generated
    Q_INVOKABLE void remember(const QString &path, const QString &keyFile);
    Q_INVOKABLE void forget(const QString &path);
    Q_INVOKABLE bool browse(const QString &address);
    Q_INVOKABLE static QString localPath(const QUrl &url) { return url.toLocalFile(); }
    Q_INVOKABLE static QString withSuffix(const QString &path, const QString &suffix);
    Q_INVOKABLE static bool exists(const QString &path);
    Guard *guard() { return &m_guard; }

Q_SIGNALS:
    void changed();
    void recentChanged();

private:
    void set(const char *key, const QVariant &value);

    Vault *m_vault;
    Clip *m_clip;
    Guard m_guard;
    QSettings m_settings;
};
