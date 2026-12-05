#include "inventoryclient.h"

#include <QCommandLineParser>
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
    parser.addOption(setup);
    parser.addOption(inventory);
    parser.process(app);

    if (parser.isSet(setup) && parser.isSet(inventory)) {
        QTextStream(stderr) << "--setup and --inventory cannot be combined.\n";
        return 2;
    }

    std::unique_ptr<InventoryClient> client;
    if (parser.isSet(inventory))
        client = std::make_unique<InventoryClient>(QDBusConnection::systemBus());

    QQmlApplicationEngine engine;
    engine.setInitialProperties({{QStringLiteral("setup"), parser.isSet(setup)},
                                 {QStringLiteral("inventory"), QVariant::fromValue<QObject *>(client.get())}});
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule(QStringLiteral("Prata.Installer"), QStringLiteral("Main"));
    if (client)
        client->refresh();
    return app.exec();
}
