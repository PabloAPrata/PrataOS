#pragma once

#include <QByteArrayView>
#include <QDBusConnection>
#include <QDBusUnixFileDescriptor>

namespace Prata {

[[nodiscard]] QDBusUnixFileDescriptor createCredentialMemfd(
    const QDBusConnection &bus,
    QByteArrayView userPassword,
    QByteArrayView rootPassword);

}
