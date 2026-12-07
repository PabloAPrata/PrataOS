#include "credentialmemfd.h"

#include <QCoreApplication>
#include <QDBusMessage>
#include <QVariant>
#include <cstdio>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);

    const auto bus = QDBusConnection::sessionBus();

    const auto fd = Prata::createCredentialMemfd(
        bus, "qa-user", "qa-root");

    if (!fd.isValid())
        return 1;

    const auto name = QStringLiteral(
        "org.prataos.Installer1.CredentialTransportTest");

    auto request = QDBusMessage::createMethodCall(
        name,
        QStringLiteral(
            "/org/prataos/Installer1/CredentialTransportTest"),
        name,
        QStringLiteral("ValidateCredentialsFd"));

    request << QVariant::fromValue(fd);

    const auto reply = bus.call(
        request, QDBus::Block, 5000);

    if (reply.type() != QDBusMessage::ReplyMessage
        || reply.signature() != QStringLiteral("s")
        || reply.arguments().size() != 1
        || reply.arguments().constFirst().toString()
            != QStringLiteral("accepted"))
        return 2;

    std::puts("qt-rust-credential-transport-ok");

    return 0;
}
