// SPDX-License-Identifier: GPL-3.0-or-later
#include "app.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>
#include <QUrl>

using namespace Qt::StringLiterals;

App::App(Vault *vault, Clip *clip, QObject *parent)
    : QObject(parent)
    , m_vault(vault)
    , m_clip(clip)
{
    m_guard.setMinutes(lockMinutes());
    m_guard.setWithScreen(lockWithScreen());
    connect(&m_guard, &Guard::away, vault, &Vault::lock);
    connect(vault, &Vault::opened, &m_guard, &Guard::used);
}

qreal App::pace()
{
    return qBound(0.0, QSettings(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/kdeglobals"_s, QSettings::IniFormat).value(u"KDE/AnimationDurationFactor"_s, 1.0).toDouble(), 4.0);
}

void App::set(const char *key, const QVariant &value)
{
    m_settings.setValue(key, value);
    Q_EMIT changed();
}

void App::setLockMinutes(int minutes)
{
    set("lockMinutes", minutes);
    m_guard.setMinutes(lockMinutes());
}

void App::setLockWithScreen(bool on)
{
    set("lockWithScreen", on);
    m_guard.setWithScreen(on);
}

QVariantList App::recent() const
{
    QVariantList out;
    for (const QVariant &item : m_settings.value("recent").toList()) {
        const auto map = item.toMap();
        const QFileInfo file(map.value(u"path"_s).toString());
        QString folder = file.absolutePath();
        if (folder == QDir::homePath() || folder.startsWith(QDir::homePath() + u'/'))
            folder.replace(0, QDir::homePath().size(), u"~"_s);
        out << QVariantMap{{u"path"_s, file.filePath()}, {u"name"_s, file.completeBaseName()}, {u"folder"_s, folder}, {u"keyFile"_s, map.value(u"keyFile"_s)}, {u"there"_s, file.exists()}};
    }
    return out;
}

void App::remember(const QString &path, const QString &keyFile)
{
    QVariantList list = m_settings.value("recent").toList();
    list.removeIf([&](const QVariant &item) { return item.toMap().value(u"path"_s) == path; });
    list.prepend(QVariantMap{{u"path"_s, path}, {u"keyFile"_s, keyFile}});
    m_settings.setValue("recent", list.first(qMin(6, list.size())));
    Q_EMIT recentChanged();
}

void App::forget(const QString &path)
{
    QVariantList list = m_settings.value("recent").toList();
    list.removeIf([&](const QVariant &item) { return item.toMap().value(u"path"_s) == path; });
    m_settings.setValue("recent", list);
    Q_EMIT recentChanged();
}

bool App::copy(const QString &id, const QString &field, const QString &name)
{
    const QString secret = m_vault->secret(id, field);
    if (secret.isEmpty())
        return false;
    copyText(secret, name);
    return true;
}

void App::copyText(const QString &secret, const QString &name)
{
    m_guard.used();
    m_clip->copy(secret, name, clipSeconds());
}

bool App::browse(const QString &address)
{
    const QUrl url(address);
    return (url.scheme() == "https"_L1 || url.scheme() == "http"_L1) && QDesktopServices::openUrl(url);
}

QString App::withSuffix(const QString &path, const QString &suffix)
{
    return path.isEmpty() || path.endsWith(suffix, Qt::CaseInsensitive) ? path : path + suffix;
}

bool App::exists(const QString &path) { return QFileInfo::exists(path); }
