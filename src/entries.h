// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "vault.h"

#include <QAbstractListModel>
#include <QPointer>

// What a line of the list shows. No secrets.
struct Item {
    Q_GADGET
    QML_VALUE_TYPE(item)
    Q_PROPERTY(QString id MEMBER id CONSTANT)
    Q_PROPERTY(QString title MEMBER title CONSTANT)
    Q_PROPERTY(QString username MEMBER username CONSTANT)
    Q_PROPERTY(QString host MEMBER host CONSTANT)
    Q_PROPERTY(QString place MEMBER place CONSTANT)
    Q_PROPERTY(QString note MEMBER note CONSTANT) // why it needs attention
    Q_PROPERTY(QString image MEMBER image CONSTANT)
    Q_PROPERTY(int icon MEMBER icon CONSTANT)
    Q_PROPERTY(bool code MEMBER code CONSTANT)
    Q_PROPERTY(bool files MEMBER files CONSTANT)
    Q_PROPERTY(bool expired MEMBER expired CONSTANT)
    Q_PROPERTY(bool password MEMBER password CONSTANT)

public:
    QString id, title, username, host, place, note, image;
    int icon = 0;
    bool code = false, files = false, expired = false, password = false;
    bool operator==(const Item &) const = default;
};

// The entries of one page, by title. It changes line by line, so that the list keeps its place.
class Entries : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(Vault *vault MEMBER m_vault WRITE setVault NOTIFY asked)
    Q_PROPERTY(QString kind MEMBER m_kind NOTIFY asked) // all, codes, attention, group, tag, bin or search
    Q_PROPERTY(QString key MEMBER m_key NOTIFY asked) // the id of the group, the tag or the words
    Q_PROPERTY(int count READ count NOTIFY counted)

public:
    explicit Entries(QObject *parent = nullptr);
    void setVault(Vault *vault);
    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_items.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "item"}}; }
    int count() const { return m_items.size(); }
    Q_INVOKABLE Item at(int index) const { return m_items.value(index); }
    Q_INVOKABLE int find(const QString &id) const;

    static QList<Item> items(const Vault *vault, const QString &kind, const QString &key);

Q_SIGNALS:
    void asked();
    void counted();

private:
    void refresh();

    QPointer<Vault> m_vault;
    QString m_kind, m_key, m_shown;
    QList<Item> m_items;
};
