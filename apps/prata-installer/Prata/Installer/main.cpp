#include "inventoryclient.h"
#include "installclient.h"
#include "installclient.h"

#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusConnection>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QTextStream>

#include <memory>

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("Prata Installer"));
    app.setApplicationVersion(QStringLiteral("0.1.0"));
    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QIcon::setFallbackThemeName(QStringLiteral("breeze"));

    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption setup(QStringLiteral("setup"), QStringLiteral("Preview the first-boot wizard."));
    const QCommandLineOption inventory(QStringLiteral("inventory"), QStringLiteral("Read hardware inventory from Prata Engine."));
    const QCommandLineOption installQa(QStringLiteral("install-qa"),
        QStringLiteral("Run the isolated installer QA flow using the session D-Bus fixture only."));
    parser.addOption(setup);
    parser.addOption(inventory);
    const QCommandLineOption install(QStringLiteral("install"), QStringLiteral("Install PrataOS using the system service; selected disk will be formatted."));
    parser.addOption(install);
    parser.addOption(installQa);
    parser.process(app);

    if (parser.isSet(install) && (parser.isSet(setup) || parser.isSet(inventory) || parser.isSet(installQa))) {
        QTextStream(stderr) << "Select only one application mode.\n";
        return 2;
    }

    if ((parser.isSet(setup) && parser.isSet(inventory)) ||
        (parser.isSet(setup) && parser.isSet(installQa)) ||
        (parser.isSet(inventory) && parser.isSet(installQa))) {
        QTextStream(stderr) << "Select only one application mode.\n";
        return 2;
    }

    std::unique_ptr<InventoryClient> client;
    if (parser.isSet(inventory))
        client = std::make_unique<InventoryClient>(QDBusConnection::systemBus());

    std::unique_ptr<InstallClient> installClient;
    if (parser.isSet(install)) {
        const auto bus = QDBusConnection::systemBus();
        if (!bus.isConnected()) {
            QTextStream(stderr) << "System D-Bus is unavailable.\n";
            return 1;
        }
        // Never activate a service implicitly or fall back to a simulated bus.
        client = std::make_unique<InventoryClient>(bus, nullptr, false);
        installClient = std::make_unique<InstallClient>(bus);
    }
    if (parser.isSet(installQa)) {
        const auto bus = QDBusConnection::sessionBus();
        if (!bus.isConnected()) {
            QTextStream(stderr) << "Session D-Bus is unavailable.\n";
            return 1;
        }
        client = std::make_unique<InventoryClient>(bus, nullptr, false);
        installClient = std::make_unique<InstallClient>(bus);
    }

    QQmlApplicationEngine engine;
    engine.setInitialProperties({
        {QStringLiteral("setup"), parser.isSet(setup)},
        {QStringLiteral("inventory"), QVariant::fromValue<QObject *>(client.get())},
        {QStringLiteral("productionInstall"), parser.isSet(install)},
                                 {QStringLiteral("installClient"), QVariant::fromValue<QObject *>(installClient.get())}
    });
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule(QStringLiteral("Prata.Installer"), QStringLiteral("Main"));
    if (client)
        client->refresh();
    return app.exec();
}
