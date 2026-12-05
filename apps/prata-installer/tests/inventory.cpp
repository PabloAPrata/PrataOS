#include "inventoryclient.h"

#include <QDBusConnectionInterface>
#include <QProcess>
#include <QTest>

class InventoryTest final : public QObject
{
    Q_OBJECT

private slots:
    void preparesAndInvalidatesReview()
    {
        if (QProcess::execute(QStringLiteral("python3"), {QStringLiteral("-c"), QStringLiteral("import dbus; from gi.repository import GLib")}) != 0)
            QSKIP("Python dbus and GLib bindings are required for the Prepare fixture.");

        const auto bus = QDBusConnection::sessionBus();
        QVERIFY(bus.isConnected());
        QProcess fixture;
        fixture.start(QStringLiteral("python3"), {QStringLiteral(PRATA_PREPARE_FIXTURE)});
        QVERIFY(fixture.waitForStarted());
        QTRY_VERIFY(bus.interface()->isServiceRegistered(QStringLiteral("org.prataos.Installer1")).value());

        InventoryClient client(bus);
        client.refresh();
        QTRY_COMPARE(client.status(), QStringLiteral("ready"));

        for (const auto &device : {QStringLiteral("wwn-denied"), QStringLiteral("wwn-changed")}) {
            client.prepare(device);
            QTRY_COMPARE(client.reviewStatus(), QStringLiteral("unavailable"));
            QVERIFY(client.review().isEmpty());
        }

        client.prepare(QStringLiteral("wwn-qa"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        QCOMPARE(client.review().value(QStringLiteral("planId")).toString(), QStringLiteral("qa-plan"));
        QCOMPARE(client.review().value(QStringLiteral("confirmation")).toString(),
                 QStringLiteral("SIMULAR wwn-qa 9007199254740993"));
        QTRY_COMPARE_WITH_TIMEOUT(client.reviewStatus(), QStringLiteral("expired"), 3000);
        QVERIFY(client.review().isEmpty());

        client.prepare(QStringLiteral("wwn-qa"));
        client.clearReview();
        QTest::qWait(150);
        QCOMPARE(client.reviewStatus(), QStringLiteral("idle"));
        QVERIFY(client.review().isEmpty());

        client.prepare(QStringLiteral("wwn-qa"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.refresh();
        QCOMPARE(client.reviewStatus(), QStringLiteral("idle"));
        QVERIFY(client.review().isEmpty());
        QTRY_COMPARE(client.status(), QStringLiteral("ready"));

        client.prepare(QStringLiteral("wwn-qa"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        const auto confirmation = client.review().value(QStringLiteral("confirmation")).toString();
        client.startTest(confirmation + QStringLiteral(" "));
        QCOMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.startTest(confirmation);
        QCOMPARE(client.reviewStatus(), QStringLiteral("testing"));
        QVERIFY(client.review().isEmpty());
        client.startTest(confirmation);
        client.clearReview();
        QCOMPARE(client.reviewStatus(), QStringLiteral("testing"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("simulated"));
        client.startTest(confirmation);
        QCOMPARE(client.reviewStatus(), QStringLiteral("simulated"));

        client.prepare(QStringLiteral("wwn-auth-denied"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.startTest(client.review().value(QStringLiteral("confirmation")).toString());
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("rejected"));
        QVERIFY(client.review().isEmpty());

        client.prepare(QStringLiteral("wwn-auth-cancelled"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.startTest(client.review().value(QStringLiteral("confirmation")).toString());
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("cancelled"));

        client.prepare(QStringLiteral("wwn-preflight-failed"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.startTest(client.review().value(QStringLiteral("confirmation")).toString());
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("failed"));

        client.prepare(QStringLiteral("wwn-interrupt"));
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("ready"));
        client.startTest(client.review().value(QStringLiteral("confirmation")).toString());
        QCOMPARE(client.reviewStatus(), QStringLiteral("testing"));
        fixture.terminate();
        QVERIFY(fixture.waitForFinished());
        QTRY_COMPARE(client.reviewStatus(), QStringLiteral("unconfirmed"));
        QVERIFY(client.review().isEmpty());
    }

    void readsEngineOnPrivateBus()
    {
        const auto enginePath = qEnvironmentVariable("PRATA_TEST_ENGINE");
        if (enginePath.isEmpty())
            QSKIP("Set PRATA_TEST_ENGINE to the local prata-engine executable.");

        const auto bus = QDBusConnection::sessionBus();
        QVERIFY(bus.isConnected());
        InventoryClient client(bus);
        client.refresh();
        QTRY_COMPARE(client.status(), QStringLiteral("unavailable"));
        QVERIFY(client.snapshot().isEmpty());

        QProcess engine;
        engine.start(enginePath, {QStringLiteral("--session")});
        QVERIFY(engine.waitForStarted());
        QTRY_VERIFY(bus.interface()->isServiceRegistered(QStringLiteral("org.prataos.Installer1")).value());

        client.refresh();
        QTRY_COMPARE_WITH_TIMEOUT(client.status(), QStringLiteral("ready"), 17000);
        const auto inventory = client.snapshot();
        QVERIFY(!inventory.value(QStringLiteral("architecture")).toString().isEmpty());
        QVERIFY(!inventory.value(QStringLiteral("memory")).toString().isEmpty());
        QVERIFY(inventory.value(QStringLiteral("disks")).canConvert<QVariantList>());
        for (const auto &row : inventory.value(QStringLiteral("disks")).toList()) {
            const auto disk = row.toMap();
            QVERIFY(disk.contains(QStringLiteral("reasons")));
            QVERIFY(!disk.value(QStringLiteral("name")).toString().isEmpty());
            if (!inventory.value(QStringLiteral("liveMediaVerified")).toBool())
                QVERIFY(disk.value(QStringLiteral("state")).toString() != QStringLiteral("ready"));
        }

        engine.terminate();
        QVERIFY(engine.waitForFinished());
        QTRY_COMPARE(client.status(), QStringLiteral("unavailable"));
        QVERIFY(client.snapshot().isEmpty());
    }
};

QTEST_GUILESS_MAIN(InventoryTest)

#include "inventory.moc"
