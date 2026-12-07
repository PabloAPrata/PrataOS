#include "credentialmemfd.h"

#include <QtEndian>
#include <array>
#include <cerrno>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {

constexpr qsizetype MaxPasswordBytes = 1024;

class ScopedFd final {
public:
    explicit ScopedFd(int fd) : m_fd(fd) {}

    ~ScopedFd()
    {
        if (m_fd >= 0)
            ::close(m_fd);
    }

    ScopedFd(const ScopedFd &) = delete;
    ScopedFd &operator=(const ScopedFd &) = delete;

    int get() const { return m_fd; }

private:
    int m_fd;
};

bool validPassword(QByteArrayView value)
{
    if (value.isEmpty() || value.size() > MaxPasswordBytes
        || !value.isValidUtf8())
        return false;

    for (unsigned char byte : value) {
        if (byte < 0x20 || byte == 0x7f)
            return false;
    }

    return true;
}

bool writeAll(int fd, QByteArrayView data)
{
    qsizetype offset = 0;

    while (offset < data.size()) {
        const auto written = ::write(
            fd, data.data() + offset,
            static_cast<size_t>(data.size() - offset));

        if (written < 0 && errno == EINTR)
            continue;

        if (written <= 0)
            return false;

        offset += written;
    }

    return true;
}

}

namespace Prata {

QDBusUnixFileDescriptor createCredentialMemfd(
    const QDBusConnection &bus,
    QByteArrayView userPassword,
    QByteArrayView rootPassword)
{
    if (!bus.isConnected()
        || !bus.connectionCapabilities().testFlag(
            QDBusConnection::UnixFileDescriptorPassing)
        || !QDBusUnixFileDescriptor::isSupported())
        return {};

    if (!validPassword(userPassword)
        || !validPassword(rootPassword)
        || userPassword == rootPassword)
        return {};

    const ScopedFd fd(::memfd_create(
        "prata-credentials",
        MFD_CLOEXEC | MFD_ALLOW_SEALING));

    if (fd.get() < 0)
        return {};

    if (::fchmod(fd.get(), S_IRUSR | S_IWUSR) != 0)
        return {};

    std::array<char, 16> header{
        'P', 'R', 'C', 'R'
    };

    qToLittleEndian<quint16>(1, header.data() + 4);
    qToLittleEndian<quint16>(0, header.data() + 6);

    qToLittleEndian<quint32>(
        static_cast<quint32>(userPassword.size()),
        header.data() + 8);

    qToLittleEndian<quint32>(
        static_cast<quint32>(rootPassword.size()),
        header.data() + 12);

    if (!writeAll(fd.get(), QByteArrayView(
            header.data(), header.size()))
        || !writeAll(fd.get(), userPassword)
        || !writeAll(fd.get(), rootPassword))
        return {};

    constexpr std::array<int, 4> seals{
        F_SEAL_WRITE,
        F_SEAL_GROW,
        F_SEAL_SHRINK,
        F_SEAL_SEAL
    };

    int required = 0;

    for (int seal : seals) {
        if (::fcntl(fd.get(), F_ADD_SEALS, seal) != 0)
            return {};

        required |= seal;
    }

    const int actual = ::fcntl(fd.get(), F_GET_SEALS);

    if (actual < 0 || (actual & required) != required)
        return {};

    QDBusUnixFileDescriptor result(fd.get());

    if (!result.isValid())
        return {};

    const int flags = ::fcntl(
        result.fileDescriptor(), F_GETFD);

    if (flags < 0 || !(flags & FD_CLOEXEC))
        return {};

    return result;
}

}
