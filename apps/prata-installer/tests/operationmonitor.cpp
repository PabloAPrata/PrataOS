#include "operationmonitor.h"

#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QProcess>
#include <QTest>

class OperationMonitorTest final : public QObject
{
    Q_OBJECT
private slots:
    void readsSnapshotsAndFailsClosed()
    {
        // Do not silently skip the new integration test: the QA dependencies are required.
        QCOMPARE(QProcess::execute(QStringLiteral("python3"),
            {QStringLiteral("-c"), QStringLiteral("import dbus; from gi.repository import GLib")}), 0);
        const auto bus = QDBusConnection::sessionBus();
        QVERIFY(bus.isConnected());
        const auto service = QStringLiteral("org.prataos.Installer1");
        QVERIFY(!bus.interface()->isServiceRegistered(service).value());
        QProcess fixture;
        fixture.start(QStringLiteral("python3"), {QStringLiteral(PRATA_OPERATION_FIXTURE)});
        QVERIFY(fixture.waitForStarted());
        QTRY_VERIFY(bus.interface()->isServiceRegistered(service).value());
        const auto owner = bus.interface()->serviceOwner(service);
        QVERIFY(owner.isValid());
        const auto id = [](int n) { return QStringLiteral("11111111-1111-4111-8111-11111111111%1").arg(n); };
        OperationMonitor success(bus), malformed(bus), failed(bus), rollback(bus), uncertain(bus), disconnected(bus);
        QVERIFY(!success.track(id(1), service));
        QVERIFY(!success.track(QStringLiteral("invalid"), owner.value()));
        QVERIFY(success.track(id(1), owner.value()));
        QVERIFY(!success.track(id(2), owner.value()));
        QTRY_COMPARE(success.status(), QStringLiteral("succeeded"));
        QCOMPARE(success.phases().size(), 7);
        QVERIFY(malformed.track(id(2), owner.value()));
        QTRY_COMPARE(malformed.status(), QStringLiteral("indeterminate"));
        QVERIFY(malformed.phases().isEmpty());
        QVERIFY(failed.track(id(4), owner.value()));
        QTRY_COMPARE(failed.status(), QStringLiteral("failed"));
        QCOMPARE(failed.errorCode(), QStringLiteral("cleanup_failed"));
        QVERIFY(rollback.track(id(5), owner.value()));
        QTRY_COMPARE(rollback.status(), QStringLiteral("indeterminate"));
        QCOMPARE(rollback.phases().size(), 3);
        QVERIFY(uncertain.track(id(6), owner.value()));
        QTRY_COMPARE(uncertain.status(), QStringLiteral("indeterminate"));
        QVERIFY(disconnected.track(id(3), owner.value()));
        QTRY_COMPARE(disconnected.phases().size(), 2);
        fixture.terminate();
        QVERIFY(fixture.waitForFinished());
        QTRY_COMPARE(disconnected.status(), QStringLiteral("indeterminate"));
        QCOMPARE(disconnected.errorCode(), QStringLiteral("outcome_unconfirmed"));
        QCOMPARE(success.status(), QStringLiteral("succeeded"));
        QVERIFY(!disconnected.track(id(1), owner.value()));
    }
};

QTEST_GUILESS_MAIN(OperationMonitorTest)
#include "operationmonitor.moc"
