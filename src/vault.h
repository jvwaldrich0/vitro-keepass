// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QHash>
#include <QObject>
#include <QSharedPointer>
#include <QTimer>
#include <QUuid>
#include <QVariantMap>
#include <QtQmlIntegration/qqmlintegration.h>
#include <functional>

class CompositeKey;
class Database;
class Entry;
class Group;
class HealthChecker;

// The open KDBX file. The engine is the one of KeePassXC; this says what the window and the island may ask of it.
// A password only leaves it by reveal() and secret(), when the person asks for one.
class Vault : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("There is one, made by the program")
    Q_PROPERTY(bool open READ isOpen NOTIFY stateChanged)
    Q_PROPERTY(bool working READ isWorking NOTIFY stateChanged) // opening or creating
    Q_PROPERTY(bool saving READ isSaving NOTIFY savingChanged)
    Q_PROPERTY(bool unsaved READ isUnsaved NOTIFY savingChanged) // a save failed
    Q_PROPERTY(QString path READ path NOTIFY stateChanged)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QVariantList groups READ groups NOTIFY changed) // as a tree, in order: {id, name, depth, count, parent, children}
    Q_PROPERTY(QVariantList tags READ tags NOTIFY changed) // {name, count}
    Q_PROPERTY(QVariantMap counts READ counts NOTIFY changed) // all, codes, bin
    Q_PROPERTY(QString root READ root NOTIFY changed)
    Q_PROPERTY(QString protection READ protection NOTIFY changed) // how it is encrypted, in words

public:
    explicit Vault(const QString &dataFolder, QObject *parent = nullptr);
    ~Vault() override;

    bool isOpen() const { return !m_db.isNull(); }
    bool isWorking() const { return m_working; }
    bool isSaving() const { return m_saving; }
    bool isUnsaved() const { return m_failed; }
    QString path() const { return m_path; }
    QString name() const;
    QVariantList groups() const;
    QVariantList tags() const;
    QVariantMap counts() const;
    QString root() const;
    QString protection() const;
    QSharedPointer<Database> database() const { return m_db; }
    Entry *find(const QString &id) const;

    // The answer is opened() or refused().
    Q_INVOKABLE void unlock(const QString &path, const QString &password, const QString &keyFile);
    Q_INVOKABLE void create(const QString &path, const QString &name, const QString &password, const QString &keyFile);
    Q_INVOKABLE void lock();
    Q_INVOKABLE void changeKey(const QString &current, const QString &currentFile, const QString &password, const QString &keyFile); // the answer is keyChanged()
    Q_INVOKABLE void rename(const QString &name);
    Q_INVOKABLE void saveNow(); // after a save that failed
    Q_INVOKABLE static QString makeKeyFile(const QString &path); // what went wrong, or nothing

    Q_INVOKABLE QVariantMap entry(const QString &id) const; // without any secret: only where there is one
    Q_INVOKABLE QString reveal(const QString &id, const QString &field, bool raw = false) const; // raw is to edit it
    Q_INVOKABLE QVariantMap code(const QString &id) const; // the one-time code: {code, left, step}
    Q_INVOKABLE QString secret(const QString &id, const QString &field) const; // what copying takes
    Q_INVOKABLE QString webAddress(const QString &id) const; // only http and https

    Q_INVOKABLE QString save(const QString &id, const QVariantMap &fields); // a new one without an id. Returns the id
    Q_INVOKABLE static QString checkCode(const QString &text); // what is wrong with a secret of one-time codes
    Q_INVOKABLE void remove(const QStringList &ids); // to the bin, or for good from there
    Q_INVOKABLE void putBack(const QStringList &ids);
    Q_INVOKABLE void emptyBin();
    Q_INVOKABLE QString duplicate(const QString &id);
    Q_INVOKABLE void move(const QString &id, const QString &group);
    Q_INVOKABLE void revert(const QString &id, int index);
    Q_INVOKABLE void forget(const QString &id, int index); // a version of the history

    Q_INVOKABLE QString addGroup(const QString &name, const QString &parent);
    Q_INVOKABLE void renameGroup(const QString &id, const QString &name);
    Q_INVOKABLE void moveGroup(const QString &id, const QString &parent);
    Q_INVOKABLE void removeGroup(const QString &id);

    Q_INVOKABLE void attach(const QString &id, const QList<QUrl> &files);
    Q_INVOKABLE void detach(const QString &id, const QString &name);
    Q_INVOKABLE QString exportAttachment(const QString &id, const QString &name, const QUrl &to) const; // what went wrong, or nothing

    Q_INVOKABLE static QString generate(const QVariantMap &options);
    Q_INVOKABLE static QVariantMap strength(const QString &password); // {bits, level: 0 to 4}

    // for the lists
    QString concern(const Entry *entry) const; // why its password needs attention
    static QString shown(const Entry *entry, const QString &text);
    static QString hostOf(const Entry *entry);
    static bool inBin(const Entry *entry);

Q_SIGNALS:
    void stateChanged();
    void savingChanged();
    void changed();
    void opened();
    void refused(const QString &text);
    void keyChanged(const QString &problem);
    void aboutToLock(); // the last moment to save what is being written
    void locked(const QString &why);
    void told(const QString &text); // something that the person should know
    void failed(const QString &text);

private:
    static QSharedPointer<CompositeKey> makeKey(const QString &password, const QString &keyFile, QString *problem);
    void take(const QSharedPointer<Database> &db);
    void drop(const QString &why);
    void change(const std::function<void()> &what); // waits for a save that is reading the vault
    void touched();
    void store();
    bool write(QString *problem);
    bool conflict() const;
    void backup() const;
    bool rescue(); // an encrypted copy of what can't be saved in its place
    void fileChanged(bool bySaving);
    void setWorking(bool on);
    void setSaving(bool on);
    Group *group(const QString &id) const;

    QString m_folder; // of the backups
    QString m_path;
    QSharedPointer<Database> m_db;
    QTimer m_store;
    QList<std::function<void()>> m_waiting;
    mutable QSharedPointer<HealthChecker> m_health;
    mutable QHash<QUuid, QString> m_concerns;
    bool m_working = false, m_saving = false, m_failed = false, m_dirty = false, m_locking = false, m_reloading = false;
    QByteArray m_stamp; // of a file too small for the engine to notice its changes
};
