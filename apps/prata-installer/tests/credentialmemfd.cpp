#include "credentialmemfd.h"

#include <QTest>
#include <QtEndian>
#include <array>
#include <cerrno>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

class CredentialMemfdTest : public QObject {
    Q_OBJECT

private slots:
    void createsValidSealedPayload()
    {
        const auto bus = QDBusConnection::sessionBus();

        QVERIFY(bus.isConnected());
        QVERIFY(bus.connectionCapabilities().testFlag(
            QDBusConnection::UnixFileDescriptorPassing));

        const auto descriptor = Prata::createCredentialMemfd(
            bus, "qa-user", "qa-root");

        QVERIFY(descriptor.isValid());

        const int fd = descriptor.fileDescriptor();

        const int flags = ::fcntl(fd, F_GETFD);
        QVERIFY(flags >= 0);
        QVERIFY(flags & FD_CLOEXEC);

        constexpr int required =
            F_SEAL_WRITE | F_SEAL_GROW |
            F_SEAL_SHRINK | F_SEAL_SEAL;

        const int actual = ::fcntl(fd, F_GET_SEALS);
        QVERIFY(actual >= 0);
        QCOMPARE(actual & required, required);

        struct stat metadata {};
        QCOMPARE(::fstat(fd, &metadata), 0);
        QVERIFY(S_ISREG(metadata.st_mode));
        QCOMPARE(metadata.st_mode & 0777, 0600u);
        QCOMPARE(metadata.st_size, 30);

        std::array<char, 30> data{};

        QCOMPARE(::pread(fd, data.data(), data.size(), 0), 30);

        QVERIFY(QByteArrayView(data.data(), 4) == "PRCR");
        QCOMPARE(qFromLittleEndian<quint16>(data.data() + 4), 1);
        QCOMPARE(qFromLittleEndian<quint16>(data.data() + 6), 0);
        QCOMPARE(qFromLittleEndian<quint32>(data.data() + 8), 7);
        QCOMPARE(qFromLittleEndian<quint32>(data.data() + 12), 7);

        QVERIFY(QByteArrayView(data.data() + 16, 7) == "qa-user");
        QVERIFY(QByteArrayView(data.data() + 23, 7) == "qa-root");

        QCOMPARE(::pwrite(fd, "X", 1, 0), -1);
        QCOMPARE(errno, EPERM);

        QCOMPARE(::ftruncate(fd, 31), -1);
        QCOMPARE(errno, EPERM);

        QCOMPARE(::ftruncate(fd, 29), -1);
        QCOMPARE(errno, EPERM);
    }

    void rejectsInvalidPasswords()
    {
        const auto bus = QDBusConnection::sessionBus();

        const QByteArray oversized(1025, 'x');
        const QByteArray nul("a\0b", 3);
        const QByteArray invalidUtf8("\xff", 1);

        for (QByteArrayView invalid : {
            QByteArrayView(""),
            QByteArrayView("a\nb"),
            QByteArrayView("a\tb"),
            QByteArrayView("a\x7f" "b"),
            QByteArrayView(nul),
            QByteArrayView(invalidUtf8),
            QByteArrayView(oversized)
        }) {
            QVERIFY(!Prata::createCredentialMemfd(
                bus, invalid, "qa-root").isValid());

            QVERIFY(!Prata::createCredentialMemfd(
                bus, "qa-user", invalid).isValid());
        }

        QVERIFY(!Prata::createCredentialMemfd(
            bus, "same", "same").isValid());
    }

    void acceptsMaximumLengths()
    {
        const auto bus = QDBusConnection::sessionBus();

        const QByteArray user(1024, 'u');
        const QByteArray root(1024, 'r');

        const auto fd = Prata::createCredentialMemfd(
            bus, user, root);

        QVERIFY(fd.isValid());

        struct stat metadata {};
        QCOMPARE(::fstat(fd.fileDescriptor(), &metadata), 0);
        QCOMPARE(metadata.st_size, 2064);
    }

    void rejectsUnavailableConnection()
    {
        const QDBusConnection bus(
            QStringLiteral("prata-nonexistent-connection"));

        QVERIFY(!bus.isConnected());

        QVERIFY(!Prata::createCredentialMemfd(
            bus, "qa-user", "qa-root").isValid());
    }
};

QTEST_GUILESS_MAIN(CredentialMemfdTest)
#include "credentialmemfd.moc"
