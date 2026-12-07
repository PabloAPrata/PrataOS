#include "operationmonitor.h"

#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QRegularExpression>
#include <QSet>
#include <QUuid>
#include <utility>

namespace {
const auto service = QStringLiteral("org.prataos.Installer1");
const auto path = QStringLiteral("/org/prataos/Installer1");
const QStringList orderedPhases = {QStringLiteral("validate"), QStringLiteral("verify_media"),
    QStringLiteral("storage"), QStringLiteral("deploy"), QStringLiteral("configure"),
    QStringLiteral("boot"), QStringLiteral("finalize")};
const QSet<QString> failureCodes = {QStringLiteral("unsupported_environment"),
    QStringLiteral("invalid_plan"), QStringLiteral("media_unavailable"), QStringLiteral("lock_failed"),
    QStringLiteral("storage_busy"), QStringLiteral("payload_invalid"), QStringLiteral("storage_failed"),
    QStringLiteral("deploy_failed"), QStringLiteral("configuration_failed"), QStringLiteral("boot_failed"),
    QStringLiteral("verification_failed"), QStringLiteral("interrupted"), QStringLiteral("cleanup_failed")};
}

OperationMonitor::OperationMonitor(const QDBusConnection &bus, QObject *parent)
    : QObject(parent), m_bus(bus), m_service(service, bus, QDBusServiceWatcher::WatchForOwnerChange)
{
    m_timer.setInterval(500);
    connect(&m_timer, &QTimer::timeout, this, &OperationMonitor::poll);
    connect(&m_service, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &newOwner) {
        if (m_status == QStringLiteral("running") && newOwner != m_owner)
            loseOutcome();
    });
}

bool OperationMonitor::track(const QString &operationId, const QString &uniqueOwner)
{
    static const QRegularExpression uniqueName(QStringLiteral(R"(^:[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)+$)"));
    const QUuid uuid(operationId);
    if (m_status != QStringLiteral("idle") || !m_bus.isConnected() || uuid.isNull() ||
        uuid.toString(QUuid::WithoutBraces) != operationId || !uniqueName.match(uniqueOwner).hasMatch())
        return false;
    m_id = operationId;
    m_owner = uniqueOwner;
    m_status = QStringLiteral("running");
    m_errorCode = QStringLiteral("-");
    m_timer.start();
    emit changed();
    poll();
    return true;
}

void OperationMonitor::poll()
{
    if (m_status != QStringLiteral("running") || m_pending)
        return;
    if (!m_bus.isConnected()) {
        loseOutcome();
        return;
    }
    // Pin the accepted service owner. Never query a replacement service.
    auto request = QDBusMessage::createMethodCall(m_owner, path, service, QStringLiteral("GetOperation"));
    request.setAutoStartService(false);
    request << m_id;
    m_pending = new QDBusPendingCallWatcher(m_bus.asyncCall(request, 5000), this);
    connect(m_pending, &QDBusPendingCallWatcher::finished, this,
            [this](QDBusPendingCallWatcher *watcher) {
        if (watcher != m_pending)
            return;
        m_pending = nullptr;
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (m_status != QStringLiteral("running"))
            return;
        if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("(sass)") ||
            reply.arguments().size() != 1) {
            loseOutcome();
            return;
        }
        const auto argument = qvariant_cast<QDBusArgument>(reply.arguments().constFirst());
        QString status, code;
        QStringList phases;
        argument.beginStructure();
        argument >> status >> phases >> code;
        argument.endStructure();

        // A snapshot can fill missed phases, but cannot reorder or roll back history.
        if (phases.size() < m_phases.size() || phases.size() > orderedPhases.size() ||
            phases != orderedPhases.mid(0, phases.size())) {
            loseOutcome();
            return;
        }
        if (status == QStringLiteral("running") && code == QStringLiteral("-")) {
            if (m_phases != phases) {
                m_phases = phases;
                emit changed();
            }
            return;
        }
        if ((status == QStringLiteral("succeeded") && code == QStringLiteral("-") && phases == orderedPhases) ||
            (status == QStringLiteral("failed") && !phases.isEmpty() && failureCodes.contains(code)) ||
            (status == QStringLiteral("indeterminate") && code == QStringLiteral("outcome_unconfirmed"))) {
            finish(status, phases, code);
            return;
        }
        loseOutcome();
    });
}

void OperationMonitor::loseOutcome()
{
    finish(QStringLiteral("indeterminate"), m_phases, QStringLiteral("outcome_unconfirmed"));
}

void OperationMonitor::finish(QString status, QStringList phases, QString code)
{
    if (m_status != QStringLiteral("running"))
        return;
    m_timer.stop();
    if (m_pending) {
        auto *pending = m_pending;
        m_pending = nullptr;
        pending->deleteLater();
    }
    m_status = std::move(status);
    m_phases = std::move(phases);
    m_errorCode = std::move(code);
    emit changed();
}
