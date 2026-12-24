// SPDX-License-Identifier: GPL-3.0-or-later
#include "entries.h"

#include "core/Database.h"
#include "core/EntrySearcher.h"
#include "core/Group.h"
#include "core/Metadata.h"

#include <QCollator>
#include <QSet>
#include <algorithm>

using namespace Qt::StringLiterals;

Entries::Entries(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(this, &Entries::asked, this, &Entries::refresh);
}

void Entries::setVault(Vault *vault)
{
    if (vault == m_vault)
        return;
    if (m_vault)
        m_vault->disconnect(this);
    m_vault = vault;
    if (vault)
        connect(vault, &Vault::changed, this, &Entries::refresh);
    Q_EMIT asked();
}

QVariant Entries::data(const QModelIndex &index, int) const
{
    return checkIndex(index, CheckIndexOption::IndexIsValid) ? QVariant::fromValue(m_items.at(index.row())) : QVariant();
}

int Entries::find(const QString &id) const
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items.at(i).id == id)
            return i;
    return -1;
}

QList<Item> Entries::items(const Vault *vault, const QString &kind, const QString &key)
{
    if (!vault || !vault->isOpen() || kind.isEmpty())
        return {};
    const auto db = vault->database();
    QList<Entry *> from;
    if (kind == "search"_L1) {
        if (key.trimmed().isEmpty())
            return {};
        from = EntrySearcher(false, true).search(key, db->rootGroup()); // the words of KeePassXC work too, as user:ana or tag:bank
    } else if (kind == "group"_L1) {
        const Group *group = db->rootGroup()->findGroupByUuid(QUuid::fromString(key));
        if (group)
            from = group->entries();
    } else {
        from = db->rootGroup()->entriesRecursive();
    }
    QList<Item> out;
    for (const Entry *entry : std::as_const(from)) {
        if (Vault::inBin(entry) != (kind == "bin"_L1))
            continue;
        if ((kind == "codes"_L1 && !entry->hasTotp()) || (kind == "tag"_L1 && !entry->tagList().contains(key)))
            continue;
        Item item;
        if (kind == "attention"_L1) {
            item.note = vault->concern(entry);
            if (item.note.isEmpty())
                continue;
        }
        item.id = entry->uuid().toString(QUuid::WithoutBraces);
        item.title = Vault::shown(entry, entry->title());
        item.username = Vault::shown(entry, entry->username());
        item.host = Vault::hostOf(entry);
        item.place = entry->group() == db->rootGroup() ? QString() : entry->group()->name();
        item.icon = entry->iconNumber();
        item.image = entry->iconUuid().isNull() ? QString() : entry->iconUuid().toString(QUuid::WithoutBraces);
        item.code = entry->hasTotp();
        item.files = !entry->attachments()->isEmpty();
        item.expired = entry->isExpired();
        item.password = !entry->password().isEmpty();
        out << item;
    }
    QCollator order;
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(out.begin(), out.end(), [&](const Item &a, const Item &b) {
        const int by = order.compare(a.title, b.title);
        return by ? by < 0 : a.id < b.id;
    });
    return out;
}

void Entries::refresh()
{
    const QList<Item> wanted = items(m_vault, m_kind, m_key);
    const QString page = m_kind + u'/' + (m_kind == "search"_L1 ? QString() : m_key);
    if (page != m_shown || wanted.isEmpty()) {
        m_shown = page;
        if (!m_items.isEmpty() || !wanted.isEmpty()) {
            beginResetModel();
            m_items = wanted;
            endResetModel();
        }
        Q_EMIT counted();
        return;
    }
    QSet<QString> stay;
    for (const Item &item : wanted)
        stay << item.id;
    for (int i = m_items.size() - 1; i >= 0; --i)
        if (!stay.contains(m_items.at(i).id)) {
            beginRemoveRows({}, i, i);
            m_items.removeAt(i);
            endRemoveRows();
        }
    for (int i = 0; i < wanted.size(); ++i) {
        const Item &item = wanted.at(i);
        int at = i;
        while (at < m_items.size() && m_items.at(at).id != item.id)
            ++at;
        if (at == m_items.size()) {
            beginInsertRows({}, i, i);
            m_items.insert(i, item);
            endInsertRows();
            continue;
        }
        if (at != i) {
            beginMoveRows({}, at, at, {}, i);
            m_items.move(at, i);
            endMoveRows();
        }
        if (!(m_items.at(i) == item)) {
            m_items[i] = item;
            Q_EMIT dataChanged(index(i), index(i));
        }
    }
    Q_EMIT counted();
}
