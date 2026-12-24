// SPDX-License-Identifier: GPL-3.0-or-later
#include "app.h"
#include "door.h"
#include "guard.h"

#include "core/Database.h"
#include "core/Metadata.h"
#include "crypto/Crypto.h"

#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QFileInfo>
#include <QIcon>
#include <QLocale>
#include <QQmlApplicationEngine>
#include <QQuickImageProvider>
#include <QStandardPaths>
#include <QTranslator>

using namespace Qt::StringLiterals;

// The pictures that a vault keeps for its entries
class Pictures : public QQuickImageProvider
{
public:
    explicit Pictures(Vault *vault)
        : QQuickImageProvider(Image)
        , m_vault(vault)
    {
    }
    QImage requestImage(const QString &id, QSize *size, const QSize &wanted) override
    {
        QImage image;
        if (const auto db = m_vault->database())
            image.loadFromData(db->metadata()->customIcon(QUuid::fromString(id)).data);
        *size = image.size();
        return image.isNull() || !wanted.isValid() ? image : image.scaled(wanted, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }

private:
    Vault *m_vault;
};

int main(int argc, char *argv[])
{
    harden();
    QApplication app(argc, argv); // the file dialog of KDE is only for programs with widgets
    app.setOrganizationName(u"vitro-keepass"_s);
    app.setApplicationName(u"vitro-keepass"_s);
    app.setApplicationVersion(QStringLiteral(APP_VERSION));
    app.setDesktopFileName(QStringLiteral(APP_ID));
    app.setApplicationDisplayName(u"Vitro KeePass"_s);
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral(APP_ID), QIcon(u":/icon.svg"_s)));
    app.setQuitOnLastWindowClosed(false); // the window says when it ends

    QTranslator translator, engineTranslator;
    if (engineTranslator.load(QLocale(), u"engine"_s, u"_"_s, u":/i18n"_s))
        app.installTranslator(&engineTranslator);
    if (translator.load(QLocale(), u"vitro-keepass"_s, u"_"_s, u":/i18n"_s))
        app.installTranslator(&translator);

    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    parser.addPositionalArgument(u"vault"_s, QCoreApplication::translate("main", "A KDBX file to open"), u"[vault]"_s);
    parser.process(app);
    const QString asked = parser.positionalArguments().value(0);
    const QString file = asked.isEmpty() ? QString() : QFileInfo(asked).absoluteFilePath();

    if (!Crypto::init()) {
        qCritical("The cryptography of this computer doesn't pass its own test: %s", qPrintable(Crypto::errorString()));
        return 1;
    }
    Vault vault(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/vitro-keepass"_s);
    Clip clip;
    App control(&vault, &clip);
    Door door(&vault, &clip, &control);
    if (!door.claim() && QDBusConnection::sessionBus().isConnected()) { // there is one window
        const QString name = QStringLiteral(APP_ID);
        auto call = QDBusMessage::createMethodCall(name, u"/Vault"_s, name, file.isEmpty() ? u"Show"_s : u"Open"_s);
        QDBusConnection::sessionBus().call(call << file);
        return 0;
    }

    QQmlApplicationEngine engine;
    engine.addImageProvider(u"vault"_s, new Pictures(&vault));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.setInitialProperties({{u"vault"_s, QVariant::fromValue(&vault)}, {u"clip"_s, QVariant::fromValue(&clip)}, {u"control"_s, QVariant::fromValue(&control)}});
    engine.loadFromModule("VitroKeepass", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;
    const auto come = [&](const QString &page, const QString &path) { QMetaObject::invokeMethod(engine.rootObjects().constFirst(), "come", Q_ARG(QVariant, page), Q_ARG(QVariant, path)); };
    QObject::connect(&door, &Door::asked, &app, come);
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &clip, &Clip::clear);
    come({}, file);
    const int result = app.exec();
    clip.clear();
    return result;
}
