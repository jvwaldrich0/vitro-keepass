// SPDX-License-Identifier: GPL-3.0-or-later
#include "vault.h"

#include "core/AsyncTask.h"
#include "core/Database.h"
#include "core/Entry.h"
#include "core/Group.h"
#include "core/Merger.h"
#include "core/Metadata.h"
#include "core/PassphraseGenerator.h"
#include "core/PasswordGenerator.h"
#include "core/PasswordHealth.h"
#include "core/Totp.h"
#include "core/Tools.h"
#include "keys/CompositeKey.h"
#include "keys/FileKey.h"
#include "keys/PasswordKey.h"

#include <QCollator>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
constexpr int daysOfBackups = 14;
constexpr qint64 biggestAttachment = 32 << 20;

QString idOf(const QUuid &uuid) { return uuid.toString(QUuid::WithoutBraces); }
QUuid uuidOf(const QString &id) { return QUuid::fromString(id); }

QByteArray stampOf(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QCryptographicHash::hash(file.readAll(), QCryptographicHash::Sha256) : QByteArray();
}

// The attributes that already have their own place in the window
bool ownPlace(const QString &key)
{
    return key == Totp::ATTRIBUTE_OTP || key == Totp::ATTRIBUTE_SEED || key == Totp::ATTRIBUTE_SETTINGS || key.startsWith("TimeOtp-"_L1);
}

QSharedPointer<Totp::Settings> codeSettings(const QString &text)
{
    const QString clean = text.trimmed();
    if (clean.startsWith("otpauth://"_L1, Qt::CaseInsensitive))
        return Totp::parseSettings(clean);
    return Totp::createSettings(QString(clean).remove(u' ').remove(u'-').toUpper());
}
}

Vault::Vault(const QString &dataFolder, QObject *parent)
    : QObject(parent)
    , m_folder(dataFolder)
{
    m_store.setSingleShot(true);
    m_store.setInterval(0);
    connect(&m_store, &QTimer::timeout, this, &Vault::store);
}

Vault::~Vault() = default;

void Vault::setWorking(bool on)
{
    m_working = on;
    Q_EMIT stateChanged();
}

void Vault::setSaving(bool on)
{
    m_saving = on;
    Q_EMIT savingChanged();
}

QSharedPointer<CompositeKey> Vault::makeKey(const QString &password, const QString &keyFile, QString *problem)
{
    auto key = QSharedPointer<CompositeKey>::create();
    if (!password.isEmpty())
        key->addKey(QSharedPointer<PasswordKey>::create(password));
    if (!keyFile.isEmpty()) {
        auto file = QSharedPointer<FileKey>::create();
        QString why;
        if (!file->load(keyFile, &why)) {
            *problem = tr("The key file couldn't be read: %1").arg(why);
            return {};
        }
        key->addKey(file);
    }
    if (key->isEmpty()) { // the engine would accept a vault that anybody opens
        *problem = tr("Type the password or choose the key file.");
        return {};
    }
    return key;
}

void Vault::unlock(const QString &path, const QString &password, const QString &keyFile)
{
    if (m_working || m_db)
        return;
    QString problem;
    const auto key = makeKey(password, keyFile, &problem);
    if (!key) {
        Q_EMIT refused(problem);
        return;
    }
    m_path = path;
    setWorking(true);
    // out of the click that asked for it: the engine turns the event loop while it waits
    QTimer::singleShot(0, this, [this, path, key] {
        auto db = QSharedPointer<Database>::create();
        QString why;
        const bool ok = db->open(path, key, &why);
        setWorking(false);
        if (!ok) {
            // the words of the engine for a wrong key speak of a corrupt file
            const char *text = "Invalid credentials were provided, please try again.\nIf this reoccurs, then your database file may be corrupt.";
            const bool wrongKey = why.contains(QCoreApplication::translate("Kdbx4Reader", text)) || why.contains(QCoreApplication::translate("Kdbx3Reader", text));
            Q_EMIT refused(wrongKey ? tr("This password or key file doesn't open the vault.") : why);
        } else if (db->hasMinorVersionMismatch()) {
            Q_EMIT refused(tr("This vault was made by a newer program, and saving it here could lose data. Open it with KeePassXC."));
        } else {
            take(db);
            Q_EMIT opened();
        }
    });
}

void Vault::create(const QString &path, const QString &name, const QString &password, const QString &keyFile)
{
    if (m_working || m_db)
        return;
    QString problem;
    const auto key = makeKey(password, keyFile, &problem);
    if (!key) {
        Q_EMIT refused(problem);
        return;
    }
    if (!keyFile.isEmpty() && QFileInfo(path) == QFileInfo(keyFile)) {
        Q_EMIT refused(tr("The vault can't be written over its own key file."));
        return;
    }
    setWorking(true);
    QTimer::singleShot(0, this, [this, path, name, key] {
        auto db = QSharedPointer<Database>::create();
        db->metadata()->setName(name);
        db->rootGroup()->setName(tr("Vault"));
        // the same as a new one of KeePassXC: Argon2d for about a second on this computer
        auto kdf = KeePass2::uuidToKdf(KeePass2::KDF_ARGON2D);
        db->setKdf(kdf);
        kdf->setRounds(AsyncTask::runAndWaitForFuture([kdf] { return kdf->benchmark(Kdf::DEFAULT_ENCRYPTION_TIME); }));
        QString why;
        m_path = path;
        backup(); // of what may be there already
        const bool ok = AsyncTask::runAndWaitForFuture([&] { return db->setKey(key, true, true); }) && db->saveAs(path, Database::Atomic, {}, &why);
        setWorking(false);
        if (!ok) {
            Q_EMIT refused(tr("The vault couldn't be written: %1").arg(why));
            return;
        }
        take(db);
        Q_EMIT opened();
    });
}

void Vault::take(const QSharedPointer<Database> &db)
{
    m_db = db;
    m_dirty = m_failed = false;
    m_health.reset();
    m_concerns.clear();
    m_stamp = m_db->fileBlockHash().isEmpty() ? stampOf(m_path) : QByteArray();
    // queued: it can come from inside of the engine
    connect(m_db.data(), &Database::databaseFileChanged, this, &Vault::fileChanged, Qt::QueuedConnection);
    Q_EMIT stateChanged();
    Q_EMIT savingChanged();
    Q_EMIT changed();
}

void Vault::lock()
{
    if (!m_db || m_locking)
        return;
    m_locking = true;
    Q_EMIT aboutToLock();
    if (m_saving || m_reloading)
        return; // it goes on when that ends
    while (m_dirty || !m_waiting.isEmpty()) { // more can come while it writes
        for (const auto &what : std::exchange(m_waiting, {}))
            what();
        QString problem;
        if (write(&problem))
            continue;
        if (conflict()) {
            fileChanged(true); // it locks when it is done
            return;
        }
        if (!rescue()) {
            // the only copy of these changes is in the memory
            m_locking = false;
            Q_EMIT failed(tr("The vault stays open: its last changes can't be written anywhere. %1").arg(problem));
            return;
        }
        break;
    }
    drop({});
}

void Vault::drop(const QString &why)
{
    m_store.stop();
    m_waiting.clear();
    m_health.reset();
    m_concerns.clear();
    m_dirty = m_failed = m_locking = false;
    const auto db = std::exchange(m_db, {}); // it goes out after nobody shows it
    db->disconnect(this);
    Q_EMIT stateChanged();
    Q_EMIT savingChanged();
    Q_EMIT changed();
    Q_EMIT locked(why);
}

void Vault::changeKey(const QString &current, const QString &currentFile, const QString &password, const QString &keyFile)
{
    QString problem;
    const auto old = makeKey(current, currentFile, &problem);
    if (!m_db || !old || old->rawKey() != m_db->key()->rawKey()) {
        Q_EMIT keyChanged(tr("The current password or key file isn't right."));
        return;
    }
    const auto key = makeKey(password, keyFile, &problem);
    if (!key) {
        Q_EMIT keyChanged(problem);
        return;
    }
    change([this, key] {
        m_db->setKey(key, true, false, false); // the engine derives it when it writes
        QTimer::singleShot(0, this, [this] { Q_EMIT keyChanged({}); });
    });
}

QString Vault::makeKeyFile(const QString &path)
{
    if (QFileInfo::exists(path)) // it could be the key of another vault
        return tr("That file already exists. Choose another name.");
    QString why;
    if (!FileKey::create(path, &why))
        return why;
    QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner);
    return {};
}

// --- saving

void Vault::change(const std::function<void()> &what)
{
    if (!m_db)
        return;
    if (m_saving || m_reloading) {
        m_waiting << what;
        return;
    }
    what();
    touched();
}

void Vault::touched()
{
    m_dirty = true;
    m_health.reset();
    m_concerns.clear();
    m_store.start();
    Q_EMIT changed();
}

void Vault::saveNow()
{
    if (m_db && !m_saving)
        store();
}

void Vault::store()
{
    if (!m_db || m_saving || m_reloading)
        return;
    QString problem;
    if (!write(&problem)) {
        if (conflict()) {
            fileChanged(true);
            return;
        }
        if (!m_locking)
            Q_EMIT failed(tr("Not saved: %1").arg(problem));
    }
    const auto waiting = std::exchange(m_waiting, {});
    for (const auto &what : waiting)
        what();
    if (!waiting.isEmpty())
        touched();
    if (m_locking) { // asked while it was saving
        m_locking = false;
        lock();
    }
}

// Whether the file isn't the one that was read or written here
bool Vault::conflict() const
{
    QFile file(m_path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    return m_stamp.isEmpty() ? QCryptographicHash::hash(file.read(1024), QCryptographicHash::Md5) != m_db->fileBlockHash() : stampOf(m_path) != m_stamp;
}

bool Vault::write(QString *problem)
{
    if (conflict())
        return false;
    setSaving(true);
    backup();
    m_dirty = false;
    const bool ok = m_db->save(Database::Atomic, {}, problem);
    m_failed = !ok;
    if (!ok)
        m_dirty = true;
    else
        m_stamp = m_db->fileBlockHash().isEmpty() ? stampOf(m_path) : QByteArray();
    setSaving(false);
    return ok;
}

// The file as it was before this save, and the first one of each day. They are as encrypted as the vault.
void Vault::backup() const
{
    const QFileInfo file(m_path);
    if (!file.exists())
        return;
    const QString key = QString::fromLatin1(QCryptographicHash::hash(file.canonicalFilePath().toUtf8(), QCryptographicHash::Sha256).toHex().first(8));
    QDir dir(m_folder + u"/backups/"_s + file.completeBaseName() + u'-' + key);
    dir.mkpath(u"."_s);
    QFile::setPermissions(m_folder, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    const auto copy = [&](const QString &name) {
        const QString to = dir.filePath(name), half = to + u".part"_s;
        QFile::remove(half);
        if (!QFile::copy(m_path, half))
            return;
        QFile::setPermissions(half, QFile::ReadOwner | QFile::WriteOwner);
        QFile::remove(to);
        QFile::rename(half, to);
    };
    copy(u"previous.kdbx"_s);
    const QString today = QDate::currentDate().toString(Qt::ISODate) + u".kdbx"_s;
    if (!dir.exists(today))
        copy(today);
    QStringList days = dir.entryList({u"???\?-?\?-??.kdbx"_s}, QDir::Files, QDir::Name);
    while (days.size() > daysOfBackups)
        dir.remove(days.takeFirst());
}

bool Vault::rescue()
{
    const QString folder = m_folder + u"/rescued"_s;
    QDir().mkpath(folder);
    const QString to = folder + u'/' + QFileInfo(m_path).completeBaseName() + u'-' + QDateTime::currentDateTime().toString(u"yyyyMMdd-HHmmss"_s) + u".kdbx"_s;
    if (!m_db->saveAs(to))
        return false;
    Q_EMIT told(tr("The last changes couldn't go into the vault. They are in %1, with the same password.").arg(to));
    return true;
}

// Another program wrote the file. What isn't saved here yet is merged with it, as KeePassXC does.
void Vault::fileChanged(bool bySaving)
{
    if (!m_db || m_saving || m_reloading)
        return;
    if (!QFileInfo::exists(m_path)) {
        m_dirty = m_failed = true;
        Q_EMIT savingChanged();
        Q_EMIT told(tr("The file of the vault is gone. Save to write it again."));
        return;
    }
    m_reloading = true;
    auto fresh = QSharedPointer<Database>::create();
    bool ok = false;
    for (int i = 0; i < 4 && !ok; ++i) { // the other program may still be writing
        if (i)
            Tools::wait(400);
        ok = fresh->open(m_path, m_db->key());
    }
    m_reloading = false;
    if (!ok) {
        if (!m_dirty || rescue())
            drop(tr("Another program changed the vault, and it doesn't open with the same password anymore."));
        else
            Q_EMIT failed(tr("Another program changed the vault. The changes made here can't be saved."));
        m_locking = false;
        return;
    }
    const bool merge = m_dirty || bySaving;
    const auto waiting = std::exchange(m_waiting, {});
    const bool locking = std::exchange(m_locking, false);
    if (merge)
        Merger(m_db.data(), fresh.data()).merge();
    const auto old = m_db; // until the lists let it go
    old->disconnect(this);
    take(fresh);
    m_waiting = waiting;
    Q_EMIT told(merge ? tr("Another program changed the vault. Its changes and yours are together now.") : tr("Another program changed the vault. This is how it is now."));
    if (merge || !waiting.isEmpty()) {
        m_dirty = true;
        store();
    }
    if (locking)
        lock();
}

// --- reading

QString Vault::name() const
{
    if (m_db && !m_db->metadata()->name().isEmpty())
        return m_db->metadata()->name();
    return QFileInfo(m_path).completeBaseName();
}

void Vault::rename(const QString &name)
{
    if (m_db && name.trimmed() != m_db->metadata()->name())
        change([this, name] { m_db->metadata()->setName(name.trimmed()); });
}

QString Vault::root() const { return m_db ? idOf(m_db->rootGroup()->uuid()) : QString(); }

QString Vault::protection() const
{
    if (!m_db)
        return {};
    const QString cipher = m_db->cipher() == KeePass2::CIPHER_CHACHA20 ? u"ChaCha20"_s : m_db->cipher() == KeePass2::CIPHER_TWOFISH ? u"Twofish"_s : u"AES-256"_s;
    return u"KDBX %1.%2, %3, %4"_s.arg(m_db->formatVersion() >> 16).arg(m_db->formatVersion() & 0xffff).arg(cipher, m_db->kdf()->toString());
}

Group *Vault::group(const QString &id) const { return m_db ? m_db->rootGroup()->findGroupByUuid(uuidOf(id)) : nullptr; }
Entry *Vault::find(const QString &id) const { return m_db && !id.isEmpty() ? m_db->rootGroup()->findEntryByUuid(uuidOf(id)) : nullptr; }
bool Vault::inBin(const Entry *entry) { return entry->isRecycled(); }

// A text with its {REF:U@I:…} and others filled in, unless that would put a secret where only names are shown
QString Vault::shown(const Entry *entry, const QString &text)
{
    static const QRegularExpression secret(u"\\{(PASSWORD|TOTP|NOTES|S:|T-|REF:[PNO]@|URL:(PASSWORD|USERINFO))"_s, QRegularExpression::CaseInsensitiveOption);
    if (!text.contains(u'{') || text.contains(secret))
        return text;
    const QString filled = entry->resolveMultiplePlaceholders(text), password = entry->resolveMultiplePlaceholders(entry->password());
    return !password.isEmpty() && filled.contains(password) ? text : filled;
}

QString Vault::hostOf(const Entry *entry)
{
    const QString text = shown(entry, entry->url());
    const QUrl url = QUrl::fromUserInput(text);
    return url.isValid() && !url.host().isEmpty() ? url.host().remove(QRegularExpression(u"^www\\."_s)) : text;
}

QVariantList Vault::groups() const
{
    QVariantList out;
    if (!m_db)
        return out;
    const Group *bin = m_db->metadata()->recycleBin();
    const std::function<void(const Group *, int)> walk = [&](const Group *group, int depth) {
        for (const Group *child : group->children()) {
            if (child == bin)
                continue;
            out << QVariantMap{{u"id"_s, idOf(child->uuid())}, {u"name"_s, child->name()}, {u"depth"_s, depth}, {u"count"_s, child->entries().size()}, {u"parent"_s, idOf(group->uuid())}, {u"children"_s, child->children().size()}};
            walk(child, depth + 1);
        }
    };
    walk(m_db->rootGroup(), 0);
    return out;
}

QVariantList Vault::tags() const
{
    if (!m_db)
        return {};
    QMap<QString, int> found;
    for (const Entry *entry : m_db->rootGroup()->entriesRecursive())
        if (!inBin(entry))
            for (const QString &tag : entry->tagList())
                ++found[tag];
    QVariantList out;
    for (const auto &[tag, count] : found.asKeyValueRange())
        out << QVariantMap{{u"name"_s, tag}, {u"count"_s, count}};
    return out;
}

QVariantMap Vault::counts() const
{
    int all = 0, codes = 0, bin = 0;
    if (m_db) {
        for (const Entry *entry : m_db->rootGroup()->entriesRecursive()) {
            const bool gone = inBin(entry);
            gone ? ++bin : ++all;
            codes += !gone && entry->hasTotp();
        }
        if (const Group *trash = m_db->metadata()->recycleBin()) // an empty group there also can be cleared
            bin += trash->children().size();
    }
    return {{u"all"_s, all}, {u"codes"_s, codes}, {u"bin"_s, bin}};
}

QString Vault::concern(const Entry *entry) const
{
    if (!m_db || entry->password().isEmpty() || entry->excludeFromReports())
        return {};
    const auto known = m_concerns.constFind(entry->uuid());
    if (known != m_concerns.cend())
        return *known;
    if (!m_health)
        m_health.reset(new HealthChecker(m_db));
    const auto health = m_health->evaluate(entry);
    QString why;
    if (entry->isExpired())
        why = tr("Expired");
    else if (!entry->attributes()->isReference(EntryAttributes::PasswordKey) && health->quality() <= PasswordHealth::Quality::Weak)
        why = health->scoreReason().isEmpty() ? tr("Weak password") : health->scoreReason().section(u'\n', 0, 0);
    m_concerns.insert(entry->uuid(), why);
    return why;
}

QVariantMap Vault::entry(const QString &id) const
{
    const Entry *entry = find(id);
    if (!entry)
        return {};
    QVariantList attributes, attachments, history;
    for (const QString &key : entry->attributes()->customKeys()) {
        if (ownPlace(key))
            continue;
        const bool hidden = entry->attributes()->isProtected(key);
        attributes << QVariantMap{{u"name"_s, key}, {u"hidden"_s, hidden}, {u"value"_s, hidden ? QString() : entry->attributes()->value(key)}};
    }
    for (const QString &key : entry->attachments()->keys())
        attachments << QVariantMap{{u"name"_s, key}, {u"size"_s, QLocale().formattedDataSize(entry->attachments()->value(key).size())}};
    const auto &versions = entry->historyItems();
    for (int i = versions.size() - 1; i >= 0; --i) {
        const Entry *next = i + 1 < versions.size() ? versions.at(i + 1) : entry;
        history << QVariantMap{{u"index"_s, i}, {u"date"_s, versions.at(i)->timeInfo().lastModificationTime().toLocalTime()}, {u"changed"_s, versions.at(i)->password() != next->password() ? tr("Another password") : versions.at(i)->title() != next->title() ? tr("Another title") : versions.at(i)->username() != next->username() ? tr("Another username") : tr("Other details")}};
    }
    const Group *group = entry->group();
    return {
        {u"id"_s, id},
        {u"title"_s, entry->title()},
        {u"username"_s, shown(entry, entry->username())},
        {u"rawUsername"_s, entry->username()},
        {u"url"_s, entry->url()},
        {u"host"_s, hostOf(entry)},
        {u"notes"_s, entry->notes()},
        {u"tags"_s, entry->tagList()},
        {u"group"_s, idOf(group->uuid())},
        {u"place"_s, group == m_db->rootGroup() ? QString() : group->hierarchy().mid(1).join(u" / "_s)},
        {u"hasPassword"_s, !entry->password().isEmpty()},
        {u"level"_s, strength(entry->resolveMultiplePlaceholders(entry->password())).value(u"level"_s)},
        {u"concern"_s, inBin(entry) ? QString() : concern(entry)},
        {u"hasCode"_s, entry->hasTotp()},
        {u"attributes"_s, attributes},
        {u"attachments"_s, attachments},
        {u"history"_s, history},
        {u"icon"_s, entry->iconNumber()},
        {u"image"_s, entry->iconUuid().isNull() ? QString() : idOf(entry->iconUuid())},
        {u"created"_s, entry->timeInfo().creationTime().toLocalTime()},
        {u"modified"_s, entry->timeInfo().lastModificationTime().toLocalTime()},
        {u"expires"_s, entry->timeInfo().expires() ? entry->timeInfo().expiryTime().toLocalTime().date().toString(Qt::ISODate) : QString()},
        {u"expired"_s, entry->isExpired()},
        {u"binned"_s, inBin(entry)},
    };
}

QString Vault::reveal(const QString &id, const QString &field, bool raw) const
{
    const Entry *entry = find(id);
    if (!entry)
        return {};
    if (field == "otp"_L1)
        return entry->hasTotp() ? Totp::writeSettings(entry->totpSettings(), entry->title(), entry->username(), true) : QString();
    if (!entry->attributes()->hasKey(field))
        return {};
    const QString value = entry->attributes()->value(field);
    return raw ? value : entry->resolveMultiplePlaceholders(value);
}

QString Vault::secret(const QString &id, const QString &field) const
{
    return field == "code"_L1 ? code(id).value(u"code"_s).toString() : reveal(id, field);
}

QVariantMap Vault::code(const QString &id) const
{
    const Entry *entry = find(id);
    if (!entry || !entry->hasTotp())
        return {};
    bool ok = false;
    const QString code = entry->totp(&ok);
    const int step = qMax(1u, entry->totpSettings()->step);
    return {{u"code"_s, ok ? code : QString()}, {u"step"_s, step}, {u"left"_s, step - int(QDateTime::currentSecsSinceEpoch() % step)}};
}

QString Vault::webAddress(const QString &id) const
{
    const Entry *entry = find(id);
    if (!entry)
        return {};
    const QUrl url = QUrl::fromUserInput(entry->resolveMultiplePlaceholders(entry->url()));
    // never cmd:// or file://, which a shared vault could use to run something
    return url.isValid() && !url.host().isEmpty() && (url.scheme() == "https"_L1 || url.scheme() == "http"_L1) ? url.toString(QUrl::FullyEncoded) : QString();
}

// --- changing

QString Vault::checkCode(const QString &text)
{
    if (text.trimmed().isEmpty())
        return {};
    const auto settings = codeSettings(text);
    static const QRegularExpression base32(u"^[A-Z0-8]+=*$"_s, QRegularExpression::CaseInsensitiveOption); // the engine drops what it doesn't know
    if (!settings || !settings->key.contains(base32))
        return tr("This isn't a secret of one-time codes.");
    bool ok = false;
    Totp::generateTotp(settings, &ok);
    return ok && Totp::checkValidSettings(settings).isEmpty() ? QString() : tr("This isn't a secret of one-time codes.");
}

QString Vault::save(const QString &id, const QVariantMap &fields)
{
    if (!m_db)
        return {};
    const QUuid uuid = id.isEmpty() ? QUuid::createUuid() : uuidOf(id);
    change([this, uuid, fields, fresh = id.isEmpty()] {
        Entry *entry = nullptr;
        if (fresh) {
            entry = new Entry;
            entry->setUuid(uuid);
        } else if (!(entry = m_db->rootGroup()->findEntryByUuid(uuid))) {
            return;
        }
        if (!fresh)
            entry->beginUpdate();
        const auto text = [&](const QString &name, auto set) {
            if (fields.contains(name))
                (entry->*set)(fields.value(name).toString());
        };
        text(u"title"_s, &Entry::setTitle);
        text(u"username"_s, &Entry::setUsername);
        text(u"password"_s, &Entry::setPassword);
        text(u"url"_s, &Entry::setUrl);
        text(u"notes"_s, &Entry::setNotes);
        if (fields.contains(u"tags"_s))
            entry->setTags(fields.value(u"tags"_s).toStringList().join(u';'));
        if (fields.contains(u"expires"_s)) {
            const QDate day = QDate::fromString(fields.value(u"expires"_s).toString(), Qt::ISODate);
            entry->setExpires(day.isValid());
            if (day.isValid() && entry->timeInfo().expiryTime().toLocalTime().date() != day)
                entry->setExpiryTime(day.startOfDay().toUTC());
        }
        if (fields.contains(u"attributes"_s)) { // [{name, value, hidden}], all of them. No value at all: as it was
            const auto wanted = fields.value(u"attributes"_s).toList();
            QMap<QString, std::pair<QString, bool>> values;
            for (const QVariant &item : wanted) {
                const auto map = item.toMap();
                const QString name = map.value(u"name"_s).toString().trimmed(), was = map.value(u"was"_s).toString();
                if (name.isEmpty() || ownPlace(name) || EntryAttributes::DefaultAttributes.contains(name))
                    continue;
                values.insert(name, {map.contains(u"value"_s) ? map.value(u"value"_s).toString() : entry->attributes()->value(was), map.value(u"hidden"_s).toBool()});
            }
            for (const QString &key : entry->attributes()->customKeys())
                if (!ownPlace(key) && !values.contains(key))
                    entry->attributes()->remove(key);
            for (const auto &[name, value] : values.asKeyValueRange())
                entry->attributes()->set(name, value.first, value.second);
        }
        if (!fresh)
            entry->endUpdate();
        if (fields.contains(u"otp"_s)) { // it makes its own version in the history
            const QString text = fields.value(u"otp"_s).toString();
            entry->setTotp(text.trimmed().isEmpty() ? nullptr : codeSettings(text));
            if (fresh)
                entry->removeHistoryItems(QList<Entry *>(entry->historyItems()));
        }
        Group *to = group(fields.value(u"group"_s).toString());
        if (fresh)
            entry->setGroup(to ? to : m_db->rootGroup());
        else if (to && to != entry->group())
            entry->setGroup(to);
    });
    return idOf(uuid);
}

void Vault::remove(const QStringList &ids)
{
    change([this, ids] {
        for (const QString &id : ids)
            if (Entry *entry = find(id)) {
                if (inBin(entry))
                    delete entry; // it leaves its id among the deleted ones, for merging
                else
                    m_db->recycleEntry(entry);
            }
    });
}

void Vault::putBack(const QStringList &ids)
{
    change([this, ids] {
        for (const QString &id : ids)
            if (Entry *entry = find(id); entry && inBin(entry)) {
                Group *before = entry->previousParentGroup();
                entry->setGroup(before && !before->isRecycled() ? before : m_db->rootGroup());
            }
    });
}

void Vault::emptyBin()
{
    change([this] { m_db->emptyRecycleBin(); });
}

QString Vault::duplicate(const QString &id)
{
    const Entry *entry = find(id);
    if (!entry)
        return {};
    const QUuid uuid = QUuid::createUuid();
    change([this, id, uuid] {
        if (const Entry *entry = find(id)) {
            Entry *copy = entry->clone(Entry::CloneDefault);
            copy->setUuid(uuid);
            copy->setTitle(tr("%1 (copy)").arg(entry->title()));
            copy->setGroup(const_cast<Group *>(entry->group()));
        }
    });
    return idOf(uuid);
}

void Vault::move(const QString &id, const QString &to)
{
    change([this, id, to] {
        Entry *entry = find(id);
        Group *where = group(to);
        if (entry && where && entry->group() != where)
            entry->setGroup(where);
    });
}

void Vault::revert(const QString &id, int index)
{
    change([this, id, index] {
        Entry *entry = find(id);
        if (!entry || index < 0 || index >= entry->historyItems().size())
            return;
        entry->beginUpdate(); // what it is now becomes a version too
        entry->copyDataFrom(entry->historyItems().at(index));
        entry->endUpdate();
    });
}

void Vault::forget(const QString &id, int index)
{
    change([this, id, index] {
        Entry *entry = find(id);
        if (entry && index >= 0 && index < entry->historyItems().size())
            entry->removeHistoryItems({entry->historyItems().at(index)});
    });
}

QString Vault::addGroup(const QString &name, const QString &parent)
{
    if (!m_db || name.trimmed().isEmpty())
        return {};
    const QUuid uuid = QUuid::createUuid();
    change([this, name, parent, uuid] {
        Group *to = group(parent), *fresh = new Group;
        fresh->setUuid(uuid);
        fresh->setName(name.trimmed());
        fresh->setParent(to ? to : m_db->rootGroup());
    });
    return idOf(uuid);
}

void Vault::renameGroup(const QString &id, const QString &name)
{
    if (!name.trimmed().isEmpty())
        change([this, id, name] {
            if (Group *it = group(id))
                it->setName(name.trimmed());
        });
}

void Vault::moveGroup(const QString &id, const QString &parent)
{
    change([this, id, parent] {
        Group *it = group(id), *to = group(parent);
        if (it && to && it != m_db->rootGroup() && !it->groupsRecursive(true).contains(to)) // not inside of itself
            it->setParent(to);
    });
}

void Vault::removeGroup(const QString &id)
{
    change([this, id] {
        if (Group *it = group(id); it && it != m_db->rootGroup() && it != m_db->metadata()->recycleBin())
            m_db->recycleGroup(it);
    });
}

void Vault::attach(const QString &id, const QList<QUrl> &files)
{
    QList<std::pair<QString, QByteArray>> read;
    for (const QUrl &url : files) {
        QFile file(url.toLocalFile());
        if (QFileInfo(file).size() > biggestAttachment)
            Q_EMIT failed(tr("%1 is too big for a vault. The limit is 32 MB.").arg(url.fileName()));
        else if (!file.open(QIODevice::ReadOnly))
            Q_EMIT failed(tr("The file couldn't be read: %1").arg(file.errorString()));
        else
            read << std::pair(url.fileName(), file.readAll());
    }
    if (read.isEmpty())
        return;
    change([this, id, read] {
        Entry *entry = find(id);
        if (!entry)
            return;
        entry->beginUpdate();
        for (const auto &[name, bytes] : read) {
            QString free = name;
            for (int i = 2; entry->attachments()->hasKey(free) && entry->attachments()->value(free) != bytes; ++i)
                free = u"%1 (%2)%3"_s.arg(QFileInfo(name).completeBaseName()).arg(i).arg(QFileInfo(name).suffix().isEmpty() ? QString() : u'.' + QFileInfo(name).suffix());
            entry->attachments()->set(free, bytes);
        }
        entry->endUpdate();
    });
}

void Vault::detach(const QString &id, const QString &name)
{
    change([this, id, name] {
        if (Entry *entry = find(id); entry && entry->attachments()->hasKey(name)) {
            entry->beginUpdate();
            entry->attachments()->remove(name);
            entry->endUpdate();
        }
    });
}

QString Vault::exportAttachment(const QString &id, const QString &name, const QUrl &to) const
{
    const Entry *entry = find(id);
    if (!entry || !entry->attachments()->hasKey(name))
        return tr("It isn't there anymore.");
    QSaveFile file(to.toLocalFile());
    if (!file.open(QIODevice::WriteOnly))
        return file.errorString();
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    file.write(entry->attachments()->value(name));
    return file.commit() ? QString() : file.errorString();
}

// --- passwords

QString Vault::generate(const QVariantMap &options)
{
    if (options.value(u"words"_s).toBool()) {
        PassphraseGenerator words;
        words.setDefaultWordList();
        words.setWordCount(qBound(3, options.value(u"count"_s, 6).toInt(), 20));
        words.setWordSeparator(options.value(u"separator"_s, u"-"_s).toString());
        words.setWordCase(options.value(u"capitals"_s).toBool() ? PassphraseGenerator::TITLECASE : PassphraseGenerator::LOWERCASE);
        return words.isWordListValid() ? words.generatePassphrase() : QString();
    }
    PasswordGenerator::CharClasses classes;
    classes.setFlag(PasswordGenerator::LowerLetters, options.value(u"lower"_s, true).toBool());
    classes.setFlag(PasswordGenerator::UpperLetters, options.value(u"upper"_s, true).toBool());
    classes.setFlag(PasswordGenerator::Numbers, options.value(u"numbers"_s, true).toBool());
    if (options.value(u"symbols"_s, true).toBool())
        classes |= PasswordGenerator::SpecialCharacters;
    if (!classes)
        classes = PasswordGenerator::LowerLetters;
    PasswordGenerator letters;
    letters.setCharClasses(classes);
    PasswordGenerator::GeneratorFlags flags = PasswordGenerator::CharFromEveryGroup;
    flags.setFlag(PasswordGenerator::ExcludeLookAlike, options.value(u"clear"_s, true).toBool());
    letters.setFlags(flags);
    letters.setLength(qBound(8, options.value(u"length"_s, 20).toInt(), 128));
    return letters.isValid() ? letters.generatePassword() : QString();
}

QVariantMap Vault::strength(const QString &password)
{
    if (password.isEmpty())
        return {{u"bits"_s, 0}, {u"level"_s, 0}};
    const PasswordHealth health(password);
    return {{u"bits"_s, qRound(health.entropy())}, {u"level"_s, int(health.quality())}};
}
