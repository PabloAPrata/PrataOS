#include "installclient.h"

#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QProcess>
#include <QTest>

class InstallClientTest final : public QObject
{
    Q_OBJECT
private slots:
    void reviewsAndStartsOnlyOnce()
    {
        const auto bus = QDBusConnection::sessionBus();
        const auto service = QStringLiteral("org.prataos.Installer1");
        QVERIFY(bus.isConnected());
        QVERIFY(!bus.interface()->isServiceRegistered(service).value());
        QProcess fixture;
        fixture.start(QStringLiteral("python3"), {QStringLiteral(PRATA_INSTALL_FIXTURE)});
        QVERIFY(fixture.waitForStarted());
        QTRY_VERIFY(bus.interface()->isServiceRegistered(service).value());
        constexpr qulonglong size = 64ULL * 1024 * 1024 * 1024;
        const auto prepare = [&](InstallClient &client, const QString &device) {
            return client.prepare(device, size, QStringLiteral("prata-qa"), QStringLiteral("prataqa"), QStringLiteral("Prata QA"), QStringLiteral("us-intl"));
        };
        const QByteArray userPassword("qa-user"), rootPassword("qa-root");
        const auto start = [&](InstallClient &client) {
            return client.start(client.review().value(QStringLiteral("confirmation")).toString(), userPassword, rootPassword);
        };
        InstallClient client(bus);
        QVERIFY(!client.prepare(QStringLiteral("/dev/sda"), size, QStringLiteral("prata-qa"), QStringLiteral("prataqa"), QStringLiteral("Prata QA"), QStringLiteral("us-intl")));
        QVERIFY(prepare(client, QStringLiteral("fixture")));
        QVERIFY(!prepare(client, QStringLiteral("fixture")));
        QTRY_COMPARE(client.status(), QStringLiteral("ready"));
        QCOMPARE(client.review().value(QStringLiteral("deviceId")).toString(), QStringLiteral("fixture"));
        QCOMPARE(client.review().value(QStringLiteral("hostname")).toString(), QStringLiteral("prata-qa"));
        QCOMPARE(client.review().value(QStringLiteral("fullName")).toString(), QStringLiteral("Prata QA"));
        QCOMPARE(client.review().value(QStringLiteral("keyboard")).toString(), QStringLiteral("us-intl"));
        QVERIFY(!client.start(QStringLiteral("wrong"), userPassword, rootPassword));
        QVERIFY(!client.start(client.review().value(QStringLiteral("confirmation")).toString(), userPassword, userPassword));
        QVERIFY(client.startFromUi(client.review().value(QStringLiteral("confirmation")).toString(),
                                   QStringLiteral("qa-user"), QStringLiteral("qa-root")));
        QVERIFY(client.review().isEmpty());
        QVERIFY(!start(client));
        QVERIFY(!prepare(client, QStringLiteral("fixture")));
        QTRY_COMPARE(client.status(), QStringLiteral("succeeded"));
        QCOMPARE(client.monitor().phases().size(), 7);
        QVERIFY(!start(client));
        InstallClient badReview(bus), refused(bus), uncertain(bus), badId(bus), discarded(bus), disconnected(bus);
        QVERIFY(prepare(badReview, QStringLiteral("bad-review")));
        QTRY_COMPARE(badReview.status(), QStringLiteral("unavailable"));
        QVERIFY(!start(badReview));
        QVERIFY(prepare(discarded, QStringLiteral("fixture")));
        discarded.discardReview();
        QTRY_COMPARE(discarded.status(), QStringLiteral("idle"));
        QVERIFY(!start(discarded));
        QVERIFY(prepare(refused, QStringLiteral("denied")));
        QTRY_COMPARE(refused.status(), QStringLiteral("ready"));
        QVERIFY(start(refused));
        QTRY_COMPARE(refused.status(), QStringLiteral("rejected"));
        QVERIFY(!start(refused));
        QVERIFY(prepare(uncertain, QStringLiteral("ambiguous")));
        QTRY_COMPARE(uncertain.status(), QStringLiteral("ready"));
        QVERIFY(start(uncertain));
        QTRY_COMPARE(uncertain.status(), QStringLiteral("indeterminate"));
        QVERIFY(!prepare(uncertain, QStringLiteral("fixture")));
        QVERIFY(prepare(badId, QStringLiteral("bad-id")));
        QTRY_COMPARE(badId.status(), QStringLiteral("ready"));
        QVERIFY(start(badId));
        QTRY_COMPARE(badId.status(), QStringLiteral("indeterminate"));
        QVERIFY(prepare(disconnected, QStringLiteral("fixture")));
        QTRY_COMPARE(disconnected.status(), QStringLiteral("ready"));
        fixture.terminate();
        QVERIFY(fixture.waitForFinished());
        QTRY_COMPARE(disconnected.status(), QStringLiteral("unavailable"));
        QVERIFY(!start(disconnected));
    }
};

QTEST_GUILESS_MAIN(InstallClientTest)
#include "installclient.moc"
