// SPDX-License-Identifier: GPL-3.0-or-later
// The vault, against KeePassXC itself where it is installed. Everything is a sample, in a temporary HOME.
#include "app.h"
#include "door.h"
#include "entries.h"

#include "core/Database.h"
#include "core/Entry.h"
#include "core/Group.h"
#include "core/Metadata.h"
#include "core/Totp.h"
#include "crypto/Crypto.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

namespace
{
const QString key = u"correct horse 1ção"_s;
const QString cliPath = QStandardPaths::findExecutable(u"keepassxc-cli"_s);

struct Answer {
    int code;
    QString out;
};
Answer cli(QStringList arguments, const QStringList &answers = {key})
{
    QProcess process;
    arguments.insert(1, u"-q"_s);
    process.start(cliPath, arguments);
    process.write((answers.join(u'\n') + u'\n').toUtf8());
    process.closeWriteChannel();
    process.waitForFinished(20'000);
    const QString out = QString::fromUtf8(process.readAllStandardOutput());
    if (process.exitCode())
        qInfo("keepassxc-cli: %s", process.readAllStandardError().constData());
    return {process.exitCode(), out.endsWith(u'\n') ? out.chopped(1) : out};
}

QByteArray bytes(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}
void put(const QString &path, const QByteArray &data)
{
    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly) && file.write(data) == data.size());
}
}

#define NEEDS_CLI if (cliPath.isEmpty()) QSKIP("keepassxc-cli isn't installed")
// what was asked is on the disk
#define SETTLE(vault) QTRY_VERIFY_WITH_TIMEOUT(!(vault).isSaving() && !(vault).property("unsaved").toBool() && idle(vault), 15'000)

class TestVault : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    QString m_data;
    int m_count = 0;

    QString fresh() { return m_dir.filePath(u"v%1.kdbx"_s.arg(++m_count)); }
    static bool idle(const Vault &vault)
    {
        QTest::qWait(20);
        return !vault.isSaving();
    }
    // A vault with a cheap derivation, so that the test doesn't wait a second for each save
    bool begin(Vault &vault, const QString &path, const QString &password = key, const QString &keyFile = {})
    {
        QSignalSpy opened(&vault, &Vault::opened);
        vault.create(path, u"Samples"_s, password, keyFile);
        if (!opened.wait(20'000))
            return false;
        vault.database()->kdf()->setRounds(1);
        return true;
    }
    static QString unlock(Vault &vault, const QString &path, const QString &password = key, const QString &keyFile = {})
    {
        QSignalSpy opened(&vault, &Vault::opened), refused(&vault, &Vault::refused);
        vault.unlock(path, password, keyFile);
        (void)QTest::qWaitFor([&] { return opened.size() || refused.size(); }, 20'000);
        return opened.size() ? u"open"_s : refused.isEmpty() ? u"nothing"_s : refused.first().first().toString();
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY2(Crypto::init(), qPrintable(Crypto::errorString()));
        m_data = m_dir.filePath(u"data"_s);
        QVERIFY(QDir::homePath().startsWith(QDir::tempPath())); // never the real one
    }

    void keepassxcReadsOurs()
    {
        NEEDS_CLI;
        Vault vault(m_data);
        const QString path = fresh();
        QVERIFY(begin(vault, path));
        const QString work = vault.addGroup(u"Work"_s, {});
        vault.save({}, {{u"title"_s, u"Mail – ção"_s}, {u"username"_s, u"ana"_s}, {u"password"_s, u"p&ss <wörd>\"' 1"_s}, {u"url"_s, u"https://mail.example.com"_s}, {u"notes"_s, u"two\nlines"_s}, {u"group"_s, work}, {u"tags"_s, QStringList{u"a"_s, u"b"_s}},
            {u"otp"_s, u"JBSW Y3DP EHPK 3PXP"_s}, {u"attributes"_s, QVariantList{QVariantMap{{u"name"_s, u"PIN"_s}, {u"value"_s, u"4821"_s}, {u"hidden"_s, true}}}}});
        SETTLE(vault);
        const QString id = Entries::items(&vault, u"all"_s, {}).first().id;
        put(m_dir.filePath(u"file.bin"_s), QByteArray("\0\1\2 data", 8));
        vault.attach(id, {QUrl::fromLocalFile(m_dir.filePath(u"file.bin"_s))});
        SETTLE(vault);

        const auto show = [&](const QString &field) { return cli({u"show"_s, u"-s"_s, u"-a"_s, field, path, u"/Work/Mail – ção"_s}).out; };
        QCOMPARE(show(u"Password"_s), u"p&ss <wörd>\"' 1"_s);
        QCOMPARE(show(u"UserName"_s), u"ana"_s);
        QCOMPARE(show(u"Notes"_s), u"two\nlines"_s);
        QCOMPARE(show(u"PIN"_s), u"4821"_s);
        const QString out = m_dir.filePath(u"out.bin"_s);
        QCOMPARE(cli({u"attachment-export"_s, path, u"/Work/Mail – ção"_s, u"file.bin"_s, out}).code, 0);
        QCOMPARE(bytes(out), QByteArray("\0\1\2 data", 8));
        const QString before = vault.code(id).value(u"code"_s).toString(), theirs = cli({u"show"_s, u"-t"_s, path, u"/Work/Mail – ção"_s}).out;
        QCOMPARE(theirs.size(), 6);
        QVERIFY(theirs == before || theirs == vault.code(id).value(u"code"_s).toString()); // the time may turn between them
        QVERIFY(cli({u"db-info"_s, path}).out.contains(u"Argon2d"_s));
        QVERIFY(cli({u"ls"_s, path}, {u"wrong"_s}).code != 0);
    }

    void weReadKeepassxcs()
    {
        NEEDS_CLI;
        const QString path = fresh();
        QCOMPARE(cli({u"db-create"_s, u"-p"_s, u"-t"_s, u"100"_s, path}, {key, key}).code, 0);
        QCOMPARE(cli({u"mkdir"_s, path, u"Bank"_s}).code, 0);
        QCOMPARE(cli({u"add"_s, u"-u"_s, u"rui"_s, u"--url"_s, u"example.org"_s, u"-p"_s, path, u"Bank/Card"_s}, {key, u"sécret"_s}).code, 0);
        put(m_dir.filePath(u"in.txt"_s), "attached");
        QCOMPARE(cli({u"attachment-import"_s, path, u"Bank/Card"_s, u"in.txt"_s, m_dir.filePath(u"in.txt"_s)}).code, 0);

        Vault vault(m_data);
        QCOMPARE(unlock(vault, path), u"open"_s);
        const auto found = Entries::items(&vault, u"search"_s, u"card"_s);
        QCOMPARE(found.size(), 1);
        QCOMPARE(found.first().place, u"Bank"_s);
        QCOMPARE(vault.reveal(found.first().id, u"Password"_s), u"sécret"_s);
        QCOMPARE(vault.webAddress(found.first().id), u"http://example.org"_s);
        const QString out = m_dir.filePath(u"exported.txt"_s);
        QCOMPARE(vault.exportAttachment(found.first().id, u"in.txt"_s, QUrl::fromLocalFile(out)), QString());
        QCOMPARE(bytes(out), "attached");
        // changed here, and theirs again
        vault.save(found.first().id, {{u"password"_s, u"changed here"_s}});
        SETTLE(vault);
        QCOMPARE(cli({u"show"_s, u"-s"_s, u"-a"_s, u"Password"_s, path, u"Bank/Card"_s}).out, u"changed here"_s);
        QCOMPARE(cli({u"show"_s, u"-a"_s, u"UserName"_s, path, u"Bank/Card"_s}).out, u"rui"_s);
    }

    void keyFiles()
    {
        const QString file = m_dir.filePath(u"my.keyx"_s), path = fresh();
        QCOMPARE(Vault::makeKeyFile(file), QString());
        QVERIFY(!Vault::makeKeyFile(file).isEmpty()); // never over another
        QCOMPARE(QFile::permissions(file) & (QFile::ReadGroup | QFile::ReadOther), QFile::Permissions());
        {
            Vault vault(m_data);
            QVERIFY(begin(vault, path, key, file));
            vault.save({}, {{u"title"_s, u"One"_s}, {u"password"_s, u"x"_s}});
            SETTLE(vault);
        }
        Vault vault(m_data);
        QVERIFY(unlock(vault, path) != u"open"_s); // the password alone
        QVERIFY(unlock(vault, path, {}, file) != u"open"_s); // the file alone
        QCOMPARE(unlock(vault, path, key, file), u"open"_s);
        if (!cliPath.isEmpty())
            QCOMPARE(cli({u"show"_s, u"-k"_s, file, u"-s"_s, u"-a"_s, u"Password"_s, path, u"One"_s}).out, u"x"_s);
        // only the file
        const QString other = fresh();
        Vault second(m_data);
        QVERIFY(begin(second, other, {}, file));
        if (!cliPath.isEmpty())
            QCOMPARE(cli({u"ls"_s, u"--no-password"_s, u"-k"_s, file, other}, {}).code, 0);
        // and nothing at all isn't a key
        Vault third(m_data);
        QSignalSpy refused(&third, &Vault::refused);
        third.create(fresh(), u"x"_s, {}, {});
        QCOMPARE(refused.size(), 1);
        third.create(file, u"x"_s, key, file); // over its own key
        QCOMPARE(refused.size(), 2);
    }

    void changesTheKey()
    {
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        QSignalSpy answer(&vault, &Vault::keyChanged);
        vault.changeKey(u"not it"_s, {}, u"new"_s, {});
        QVERIFY(!answer.takeFirst().first().toString().isEmpty());
        vault.changeKey(key, {}, {}, {});
        QVERIFY(!answer.takeFirst().first().toString().isEmpty());
        vault.changeKey(key, {}, u"new"_s, {});
        QTRY_COMPARE(answer.size(), 1);
        QCOMPARE(answer.first().first().toString(), QString());
        SETTLE(vault);
        Vault again(m_data);
        QVERIFY(unlock(again, path) != u"open"_s);
        QCOMPARE(unlock(again, path, u"new"_s), u"open"_s);
    }

    void refusesWhatIsNotRight()
    {
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        vault.lock();
        QVERIFY(!vault.isOpen());
        const QByteArray good = bytes(path);
        QVERIFY(unlock(vault, path, u"wrong"_s).startsWith("This password"_L1));
        QVERIFY(unlock(vault, m_dir.filePath(u"none.kdbx"_s)) != u"open"_s);
        QByteArray bad = good;
        bad[bad.size() / 2] = char(bad.at(bad.size() / 2) ^ 1); // one bit
        const QString broken = fresh();
        put(broken, bad);
        QVERIFY(unlock(vault, broken) != u"open"_s);
        put(broken, good.first(good.size() / 2));
        QVERIFY(unlock(vault, broken) != u"open"_s);
        QByteArray newer = good;
        newer[8] = 9; // KDBX 4.9
        put(broken, newer);
        QVERIFY(unlock(vault, broken) != u"open"_s);
        QVERIFY(!vault.isOpen());
        QCOMPARE(unlock(vault, path), u"open"_s);
    }

    void historyAndBin()
    {
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        const QString id = vault.save({}, {{u"title"_s, u"A"_s}, {u"password"_s, u"first"_s}, {u"attributes"_s, QVariantList{QVariantMap{{u"name"_s, u"Token"_s}, {u"value"_s, u"t0"_s}, {u"hidden"_s, true}}}}});
        vault.save(id, {{u"password"_s, u"second"_s}});
        vault.save(id, {{u"username"_s, u"me"_s}});
        SETTLE(vault);
        auto entry = vault.entry(id);
        QCOMPARE(entry.value(u"history"_s).toList().size(), 2);
        // a hidden field without a new value keeps the one it has, also with another name
        vault.save(id, {{u"attributes"_s, QVariantList{QVariantMap{{u"name"_s, u"Key"_s}, {u"was"_s, u"Token"_s}, {u"hidden"_s, true}}}}});
        SETTLE(vault);
        QCOMPARE(vault.reveal(id, u"Key"_s), u"t0"_s);
        QCOMPARE(vault.reveal(id, u"Token"_s), QString());
        for (const QVariant &item : vault.entry(id).value(u"attributes"_s).toList())
            QCOMPARE(item.toMap().value(u"value"_s).toString(), QString()); // the window doesn't get it without asking
        vault.revert(id, 0);
        SETTLE(vault);
        QCOMPARE(vault.reveal(id, u"Password"_s), u"first"_s);
        const auto count = vault.entry(id).value(u"history"_s).toList().size();
        vault.forget(id, 0);
        QCOMPARE(vault.entry(id).value(u"history"_s).toList().size(), count - 1);

        const QString group = vault.addGroup(u"G"_s, {});
        vault.move(id, group);
        vault.remove({id});
        SETTLE(vault);
        QCOMPARE(vault.counts().value(u"bin"_s).toInt(), 1);
        QCOMPARE(Entries::items(&vault, u"all"_s, {}).size(), 0);
        QCOMPARE(Entries::items(&vault, u"search"_s, u"A"_s).size(), 0);
        vault.putBack({id});
        QCOMPARE(vault.entry(id).value(u"group"_s).toString(), group);
        vault.remove({id});
        vault.remove({id}); // from the bin it is for good
        QVERIFY(!vault.find(id));
        SETTLE(vault);
        QVERIFY(vault.database()->containsDeletedObject(QUuid::fromString(id)));

        const QString inner = vault.addGroup(u"H"_s, group);
        vault.moveGroup(group, inner); // a group can't go inside of itself
        QCOMPARE(vault.groups().size(), 2);
        QCOMPARE(vault.groups().first().toMap().value(u"id"_s).toString(), group);
        vault.removeGroup(group);
        QCOMPARE(vault.groups().size(), 0);
        vault.emptyBin();
        SETTLE(vault);
        QCOMPARE(vault.counts().value(u"bin"_s).toInt(), 0);
    }

    void oneTimeCodes()
    {
        // RFC 6238, appendix B
        const QString sha1 = u"GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"_s, sha256 = u"GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA"_s;
        const auto at = [](const QString &secret, const QString &algorithm, quint64 time) { return Totp::generateTotp(Totp::parseSettings(u"otpauth://totp/x?secret=%1&algorithm=%2&digits=8&period=30"_s.arg(secret, algorithm)), nullptr, time); };
        QCOMPARE(at(sha1, u"SHA1"_s, 59), u"94287082"_s);
        QCOMPARE(at(sha1, u"SHA1"_s, 1111111109), u"07081804"_s);
        QCOMPARE(at(sha1, u"SHA1"_s, 20000000000), u"65353130"_s);
        QCOMPARE(at(sha256, u"SHA256"_s, 59), u"46119246"_s);
        QCOMPARE(at(sha256, u"SHA256"_s, 1234567890), u"91819424"_s);
        QCOMPARE(Vault::checkCode(u"jbsw y3dp ehpk 3pxp"_s), QString());
        QCOMPARE(Vault::checkCode({}), QString());
        QVERIFY(!Vault::checkCode(u"not a secret 0189!"_s).isEmpty());
        QVERIFY(!Vault::checkCode(u"otpauth://totp/x?issuer=y"_s).isEmpty());
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        const QString id = vault.save({}, {{u"title"_s, u"C"_s}, {u"otp"_s, u"otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=8&period=60"_s}});
        QCOMPARE(vault.code(id).value(u"code"_s).toString().size(), 8);
        QCOMPARE(vault.code(id).value(u"step"_s).toInt(), 60);
        vault.save(id, {{u"otp"_s, QString()}});
        QVERIFY(vault.code(id).isEmpty());
        SETTLE(vault);
    }

    void onlyWebAddressesOpen()
    {
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        const auto address = [&](const QString &url) { return vault.webAddress(vault.save({}, {{u"title"_s, u"U"_s}, {u"url"_s, url}})); };
        QCOMPARE(address(u"https://a.example/x?y=1"_s), u"https://a.example/x?y=1"_s);
        for (const QString &bad : {u"cmd://xterm"_s, u"file:///etc/passwd"_s, u"javascript:alert(1)"_s, u"smb://host/x"_s, u"/usr/bin/xterm"_s, QString()})
            QCOMPARE(address(bad), QString());
        App app(&vault, new Clip(this));
        QVERIFY(!app.browse(u"cmd://xterm"_s) && !app.browse(u"file:///etc/passwd"_s));
        SETTLE(vault);
    }

    void generator()
    {
        QSet<QString> seen;
        for (int i = 0; i < 200; ++i) {
            const QString password = Vault::generate({{u"length"_s, 24}, {u"symbols"_s, false}});
            QCOMPARE(password.size(), 24);
            QVERIFY(password.contains(QRegularExpression(u"[a-z]"_s)) && password.contains(QRegularExpression(u"[A-Z]"_s)) && password.contains(QRegularExpression(u"[0-9]"_s)));
            QVERIFY(!password.contains(QRegularExpression(u"[^a-zA-Z0-9]"_s)));
            seen << password;
        }
        QCOMPARE(seen.size(), 200);
        QCOMPARE(Vault::generate({{u"words"_s, true}, {u"count"_s, 7}, {u"separator"_s, u" "_s}}).split(u' ').size(), 7);
        QCOMPARE(Vault::strength({}).value(u"level"_s).toInt(), 0);
        QVERIFY(Vault::strength(u"password1"_s).value(u"level"_s).toInt() < Vault::strength(Vault::generate({})).value(u"level"_s).toInt());
    }

    void takesTheChangesOfOthers()
    {
        const QString path = fresh();
        Vault ours(m_data), theirs(m_data);
        QVERIFY(begin(ours, path));
        const QString a = ours.save({}, {{u"title"_s, u"A"_s}, {u"password"_s, u"1"_s}});
        SETTLE(ours);
        QCOMPARE(unlock(theirs, path), u"open"_s);
        QSignalSpy told(&ours, &Vault::told);
        const QString b = theirs.save({}, {{u"title"_s, u"B"_s}, {u"password"_s, u"2"_s}});
        SETTLE(theirs);
        QTRY_VERIFY_WITH_TIMEOUT(ours.find(b), 20'000); // it notices by itself
        QCOMPARE(told.size(), 1);
        // both at the same time: nobody loses anything
        QTest::qWait(1100); // times in the vault are in seconds
        const QString c = theirs.save({}, {{u"title"_s, u"C"_s}});
        theirs.lock();
        ours.save(a, {{u"password"_s, u"ours"_s}});
        ours.lock();
        QTRY_VERIFY_WITH_TIMEOUT(!ours.isOpen() && !theirs.isOpen(), 20'000);
        Vault check(m_data);
        QCOMPARE(unlock(check, path), u"open"_s);
        QVERIFY(check.find(b) && check.find(c));
        QCOMPARE(check.reveal(a, u"Password"_s), u"ours"_s);
    }

    void aSaveThatFails()
    {
        QDir().mkpath(m_dir.filePath(u"closed"_s));
        const QString path = m_dir.filePath(u"closed/v.kdbx"_s), folder = m_dir.filePath(u"other data"_s);
        Vault vault(folder);
        QVERIFY(begin(vault, path));
        const QString id = vault.save({}, {{u"title"_s, u"Kept"_s}, {u"password"_s, u"yes"_s}});
        SETTLE(vault);
        const QByteArray before = bytes(path);
        QFile::setPermissions(path, QFile::ReadOwner);
        QFile::setPermissions(m_dir.filePath(u"closed"_s), QFile::ReadOwner | QFile::ExeOwner);
        QSignalSpy failed(&vault, &Vault::failed), told(&vault, &Vault::told);
        vault.save(id, {{u"password"_s, u"not in the file"_s}});
        QTRY_COMPARE_WITH_TIMEOUT(failed.size(), 1, 15'000);
        QVERIFY(vault.isUnsaved());
        QCOMPARE(bytes(path), before);
        vault.lock();
        QTRY_VERIFY_WITH_TIMEOUT(!vault.isOpen(), 15'000);
        QCOMPARE(told.size(), 1);
        QFile::setPermissions(m_dir.filePath(u"closed"_s), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        const QDir rescued(folder + u"/rescued"_s);
        QCOMPARE(rescued.entryList(QDir::Files).size(), 1);
        QCOMPARE(unlock(vault, rescued.filePath(rescued.entryList(QDir::Files).first())), u"open"_s);
        QCOMPARE(vault.reveal(id, u"Password"_s), u"not in the file"_s);
    }

    void backups()
    {
        const QString path = fresh(), folder = m_dir.filePath(u"backups here"_s);
        Vault vault(folder);
        QVERIFY(begin(vault, path));
        const QString id = vault.save({}, {{u"title"_s, u"X"_s}, {u"password"_s, u"old"_s}});
        SETTLE(vault);
        const QByteArray before = bytes(path);
        vault.save(id, {{u"password"_s, u"new"_s}});
        SETTLE(vault);
        QVERIFY(bytes(path) != before);
        QDir dir(folder + u"/backups"_s);
        QVERIFY(dir.cd(dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot).value(0)));
        QCOMPARE(bytes(dir.filePath(u"previous.kdbx"_s)), before);
        QCOMPARE(dir.entryList(QDir::Files).size(), 2);
        QCOMPARE(QFile::permissions(dir.filePath(u"previous.kdbx"_s)) & (QFile::ReadGroup | QFile::ReadOther), QFile::Permissions());
        for (int i = 10; i < 30; ++i)
            put(dir.filePath(u"2020-01-%1.kdbx"_s.arg(i)), "old");
        vault.save(id, {{u"password"_s, u"newer"_s}});
        SETTLE(vault);
        QCOMPARE(dir.entryList({u"2*.kdbx"_s}, QDir::Files).size(), 14);
        QVERIFY(!dir.exists(u"2020-01-10.kdbx"_s));
    }

    void clipboard()
    {
        Clip clip;
        QSignalSpy cleared(&clip, &Clip::cleared);
        auto *board = QGuiApplication::clipboard();
        clip.copy(u"s3cret"_s, u"Mail"_s, 1);
        QCOMPARE(board->text(), u"s3cret"_s);
        QCOMPARE(board->mimeData()->data(u"x-kde-passwordManagerHint"_s), "secret");
        QVERIFY(clip.left() == 1);
        QTRY_COMPARE_WITH_TIMEOUT(cleared.size(), 1, 3000);
        QVERIFY(board->text().isEmpty());
        QCOMPARE(clip.left(), 0);
        // what another program copied later stays
        clip.copy(u"s3cret"_s, u"Mail"_s, 1);
        board->setText(u"theirs"_s);
        QTRY_COMPARE_WITH_TIMEOUT(clip.left(), 0, 3000);
        QCOMPARE(board->text(), u"theirs"_s);
        QCOMPARE(cleared.size(), 1);
    }

    void whatTheIslandMayDo()
    {
        const QString path = fresh();
        Vault vault(m_data);
        Clip clip;
        App app(&vault, &clip);
        Door door(&vault, &clip, &app);
        QVERIFY(begin(vault, path));
        const QString id = vault.save({}, {{u"title"_s, u"Bank of Ana"_s}, {u"username"_s, u"ana"_s}, {u"password"_s, u"canary-1"_s}, {u"notes"_s, u"recovery canary-2"_s},
            {u"attributes"_s, QVariantList{QVariantMap{{u"name"_s, u"PIN"_s}, {u"value"_s, u"canary-3"_s}, {u"hidden"_s, true}}}}});
        const QString odd = vault.save({}, {{u"title"_s, u"Odd {PASSWORD}"_s}, {u"username"_s, u"{S:PIN}"_s}, {u"password"_s, u"canary-4"_s}, {u"url"_s, u"{REF:P@T:Bank}"_s}});
        // closed until the person allows it
        QVERIFY(!app.island());
        QCOMPARE(door.Search(u"bank"_s), u"[]"_s);
        QVERIFY(!door.Copy(id, u"password"_s));
        QCOMPARE(door.State().value(u"name"_s).toString(), QString());
        app.setIsland(true);
        const auto found = [&](const QString &words) { return QJsonDocument::fromJson(door.Search(words).toUtf8()).array(); };
        QCOMPARE(found(u"BANK ana"_s).size(), 1);
        QCOMPARE(found(u"bank nothing"_s).size(), 0);
        for (const QString &words : {u"canary"_s, u"password:canary"_s, u"notes:canary"_s, u"attribute:canary"_s, u"_PIN:canary"_s, u"*"_s})
            QCOMPARE(found(words).size(), 0); // the search of the window can look there; this one would tell
        QVERIFY(!door.Search(u"a"_s).contains(u"canary"_s) && !door.Search(u"odd"_s).contains(u"canary"_s));
        QCOMPARE(found(u"odd"_s).size(), 1);
        QSignalSpy cleared(&door, &Door::Cleared);
        QCOMPARE(found({}).size(), 0);
        QVERIFY(door.Copy(id, u"password"_s));
        QCOMPARE(QGuiApplication::clipboard()->text(), u"canary-1"_s);
        QCOMPARE(found({}).size(), 1); // the last ones
        QVERIFY(!door.Copy(id, u"PIN"_s) && !door.Copy(id, u"notes"_s) && !door.Copy(id, u"code"_s) && !door.Copy(u"x"_s, u"password"_s));
        clip.clear();
        QCOMPARE(cleared.size(), 1);
        vault.remove({odd});
        QVERIFY(!door.Copy(odd, u"password"_s)); // in the bin
        door.Lock();
        QTRY_VERIFY_WITH_TIMEOUT(!vault.isOpen(), 15'000);
        QCOMPARE(door.Search(u"bank"_s), u"[]"_s);
        QVERIFY(!door.Copy(id, u"password"_s));
        app.setIsland(false);
    }

    void locksAlone()
    {
        const QString path = fresh();
        Vault vault(m_data);
        Clip clip;
        App app(&vault, &clip);
        QVERIFY(begin(vault, path));
        QVERIFY(QMetaObject::invokeMethod(app.guard(), "screen", Q_ARG(bool, true)));
        QVERIFY(!vault.isOpen());
        QCOMPARE(unlock(vault, path), u"open"_s);
        app.setLockWithScreen(false);
        QMetaObject::invokeMethod(app.guard(), "screen", Q_ARG(bool, true));
        QVERIFY(vault.isOpen());
        auto *idle = app.guard()->findChild<QTimer *>();
        QCOMPARE(idle->interval(), 5 * 60'000);
        idle->setInterval(100);
        QTRY_VERIFY_WITH_TIMEOUT(!vault.isOpen(), 3000);
        app.setLockMinutes(0);
        QVERIFY(!idle->isActive());
        app.setLockMinutes(5);
        app.setLockWithScreen(true);
    }

    void placeholdersOfTheEngine()
    {
        const QString path = fresh();
        Vault vault(m_data);
        QVERIFY(begin(vault, path));
        vault.save({}, {{u"title"_s, u"Main"_s}, {u"username"_s, u"ana"_s}, {u"password"_s, u"shared pw"_s}});
        const QString id = vault.save({}, {{u"title"_s, u"Second"_s}, {u"username"_s, u"{REF:U@T:Main}"_s}, {u"password"_s, u"{REF:P@T:Main}"_s}});
        QCOMPARE(vault.entry(id).value(u"username"_s).toString(), u"ana"_s);
        QCOMPARE(vault.secret(id, u"Password"_s), u"shared pw"_s);
        QCOMPARE(vault.reveal(id, u"Password"_s, true), u"{REF:P@T:Main}"_s); // to edit it
        SETTLE(vault);
    }
};

int main(int argc, char *argv[])
{
    QTemporaryDir home;
    qputenv("HOME", home.path().toUtf8());
    for (const char *name : {"XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_RUNTIME_DIR"})
        qputenv(name, home.filePath(QString::fromLatin1(name)).toUtf8());
    QDir().mkdir(home.filePath(u"XDG_RUNTIME_DIR"_s), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    for (const char *name : {"DBUS_SESSION_BUS_ADDRESS", "DBUS_SYSTEM_BUS_ADDRESS"})
        qputenv(name, "disabled:");
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    app.setOrganizationName(u"vitro-keepass"_s);
    app.setApplicationName(u"vitro-keepass"_s);
    TestVault test;
    return QTest::qExec(&test, argc, argv);
}

#include "tst_vault.moc"
