// SPDX-License-Identifier: GPL-3.0-or-later
#include "door.h"

#include "core/Entry.h"
#include "entries.h"

#include <QDBusConnection>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
constexpr int mostFound = 20, mostLast = 5;
}

Door::Door(Vault *vault, Clip *clip, App *app, QObject *parent)
    : QObject(parent)
    , m_vault(vault)
    , m_clip(clip)
    , m_app(app)
{
    connect(vault, &Vault::stateChanged, this, &Door::Changed);
    connect(vault, &Vault::changed, this, &Door::Changed);
    connect(app, &App::changed, this, &Door::Changed);
    connect(clip, &Clip::copied, this, &Door::Changed);
    connect(clip, &Clip::cleared, this, &Door::Changed);
    connect(clip, &Clip::cleared, this, &Door::Cleared);
    connect(vault, &Vault::locked, this, [this] { m_last.clear(); });
}

bool Door::claim()
{
    auto bus = QDBusConnection::sessionBus();
    return bus.registerObject(u"/Vault"_s, this, QDBusConnection::ExportScriptableContents) && bus.registerService(QStringLiteral(APP_ID));
}

QVariantMap Door::State() const
{
    return {{u"open"_s, m_vault->isOpen()}, {u"allowed"_s, m_app->island()}, {u"name"_s, allowed() ? m_vault->name() : QString()}, {u"left"_s, m_clip->left()}, {u"seconds"_s, m_clip->seconds()}};
}

QString Door::Search(const QString &words) const
{
    QJsonArray out;
    if (allowed()) {
        const auto all = Entries::items(m_vault, u"all"_s, {});
        QList<Item> found;
        const auto asked = words.split(u' ', Qt::SkipEmptyParts);
        if (asked.isEmpty()) {
            for (const QString &id : m_last)
                for (const Item &item : all)
                    if (item.id == id)
                        found << item;
        } else {
            // only by what the answer shows: the search of the window also looks at notes and other fields, and would tell what they say
            for (const Item &item : all) {
                const QString text = QStringList{item.title, item.username, item.host, item.place}.join(u'\n');
                if (std::all_of(asked.begin(), asked.end(), [&](const QString &word) { return text.contains(word, Qt::CaseInsensitive); }))
                    found << item;
            }
        }
        for (const Item &item : found.first(qMin(found.size(), mostFound)))
            out << QJsonObject{{u"id"_s, item.id}, {u"title"_s, item.title}, {u"username"_s, item.username}, {u"place"_s, item.place}, {u"code"_s, item.code}, {u"password"_s, item.password}};
    }
    return QString::fromUtf8(QJsonDocument(out).toJson(QJsonDocument::Compact));
}

bool Door::Copy(const QString &id, const QString &what)
{
    static const QHash<QString, QString> fields{{u"password"_s, u"Password"_s}, {u"username"_s, u"UserName"_s}, {u"code"_s, u"code"_s}};
    if (!allowed() || !fields.contains(what))
        return false;
    const Entry *entry = m_vault->find(id);
    if (!entry || Vault::inBin(entry) || !m_app->copy(id, fields.value(what), Vault::shown(entry, entry->title())))
        return false;
    m_last.removeAll(id);
    m_last.prepend(id);
    m_last = m_last.first(qMin(m_last.size(), mostLast));
    return true;
}

void Door::Lock() { m_vault->lock(); }
void Door::Show(const QString &page) { Q_EMIT asked(page, {}); }
void Door::Open(const QString &path) { Q_EMIT asked({}, path); }
