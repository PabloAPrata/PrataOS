#include "inventoryclient.h"

#include <QDBusArgument>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QElapsedTimer>
#include <QLocale>

#include <limits>

namespace {
const auto service = QStringLiteral("org.prataos.Installer1");

QString dataSize(qulonglong bytes)
{
    if (bytes > static_cast<qulonglong>(std::numeric_limits<qint64>::max()))
        return QLocale().toString(bytes) + QStringLiteral(" B");
    return QLocale().formattedDataSize(static_cast<qint64>(bytes), 2, QLocale::DataSizeSIFormat);
}

QVariantMap decodeInventory(const QDBusArgument &argument)
{
    bool uefi = false;
    bool liveMediaVerified = false;
    QString architecture;
    QString cpu;
    qulonglong memory = 0;
    QVariantList disks;

    argument.beginStructure();
    argument >> uefi >> liveMediaVerified >> architecture >> cpu >> memory;
    argument.beginArray();
    while (!argument.atEnd()) {
        QString id;
        QString path;
        QString name;
        QString transport;
        qulonglong bytes = 0;
        bool eligible = false;
        QStringList reasons;
        argument.beginStructure();
        argument >> id >> path >> name >> transport >> bytes >> eligible >> reasons;
        argument.endStructure();

        // Require the prerequisites independently of the row's eligibility flag.
        const bool available = uefi && liveMediaVerified && eligible && !id.isEmpty() && reasons.isEmpty();
        QString state = QStringLiteral("unavailable");
        if (available)
            state = QStringLiteral("ready");
        else if (reasons.contains(QStringLiteral("live-media")))
            state = QStringLiteral("media");

        const auto kind = transport == QStringLiteral("usb") || transport == QStringLiteral("nvme")
            ? transport : QStringLiteral("generic");
        disks.append(QVariantMap{
            {QStringLiteral("name"), name.isEmpty() ? path : name},
            {QStringLiteral("size"), dataSize(bytes)},
            {QStringLiteral("capacityBytes"), bytes},
            {QStringLiteral("kind"), kind},
            {QStringLiteral("key"), id},
            {QStringLiteral("state"), state},
            {QStringLiteral("reasons"), reasons},
        });
    }
    argument.endArray();
    argument.endStructure();

    return {{QStringLiteral("uefi"), uefi},
            {QStringLiteral("liveMediaVerified"), liveMediaVerified},
            {QStringLiteral("architecture"), architecture},
            {QStringLiteral("cpu"), cpu},
            {QStringLiteral("memory"), dataSize(memory)},
            {QStringLiteral("disks"), disks}};
}
}

InventoryClient::InventoryClient(const QDBusConnection &bus, QObject *parent, bool autoStart)
    : QObject(parent), m_bus(bus), m_autoStart(autoStart), m_service(service, bus, QDBusServiceWatcher::WatchForOwnerChange)
{
    m_reviewTimer.setSingleShot(true);
    m_reviewTimer.setTimerType(Qt::PreciseTimer);
    connect(&m_reviewTimer, &QTimer::timeout, this, [this] { publishReview(QStringLiteral("expired")); });
    connect(&m_service, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &oldOwner, const QString &) {
        if (oldOwner.isEmpty())
            return;
        if (m_pending) {
            m_pending->deleteLater();
            m_pending = nullptr;
        }
        const bool testInterrupted = m_testPending || m_reviewStatus == QStringLiteral("unconfirmed");
        if (m_testPending) {
            m_testPending->deleteLater();
            m_testPending = nullptr;
        }
        ++m_reviewGeneration;
        publish(QStringLiteral("unavailable"));
        publishReview(testInterrupted ? QStringLiteral("unconfirmed") : QStringLiteral("unavailable"));
    });
}

void InventoryClient::publish(QString status, QVariantMap snapshot)
{
    m_status = std::move(status);
    m_snapshot = std::move(snapshot);
    emit changed();
}

void InventoryClient::refresh()
{
    if (m_pending || m_testPending)
        return;
    clearReview();

    auto request = QDBusMessage::createMethodCall(service, QStringLiteral("/org/prataos/Installer1"),
                                                 service, QStringLiteral("GetInventory"));
    request.setAutoStartService(m_autoStart);
    m_pending = new QDBusPendingCallWatcher(m_bus.asyncCall(request, 15000), this);
    connect(m_pending, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *watcher) {
        if (watcher != m_pending)
            return;
        m_pending = nullptr;
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("(bbssta(sssstbas))")) {
            publish(QStringLiteral("unavailable"));
            return;
        }
        publish(QStringLiteral("ready"), decodeInventory(qvariant_cast<QDBusArgument>(reply.arguments().constFirst())));
    });
    publish(QStringLiteral("loading"));
}

void InventoryClient::publishReview(QString status, QVariantMap review)
{
    if (status != QStringLiteral("ready"))
        m_reviewTimer.stop();
    m_reviewStatus = std::move(status);
    m_review = std::move(review);
    emit reviewChanged();
}

void InventoryClient::clearReview()
{
    if (m_testPending)
        return;
    ++m_reviewGeneration;
    publishReview(QStringLiteral("idle"));
}

void InventoryClient::prepare(const QString &deviceId)
{
    // Keep requests serialized so a superseded call cannot replace a newer engine plan.
    if (m_testPending || (m_reviewPending && m_reviewStatus == QStringLiteral("loading")))
        return;

    clearReview();
    qulonglong bytes = 0;
    if (!deviceId.isEmpty() && m_status == QStringLiteral("ready")) {
        const auto disks = m_snapshot.value(QStringLiteral("disks")).toList();
        for (const auto &row : disks) {
            const auto disk = row.toMap();
            if (disk.value(QStringLiteral("key")).toString() == deviceId &&
                disk.value(QStringLiteral("state")).toString() == QStringLiteral("ready")) {
                bytes = disk.value(QStringLiteral("capacityBytes")).toULongLong();
                break;
            }
        }
    }
    if (bytes == 0 || m_reviewPending) {
        publishReview(QStringLiteral("unavailable"));
        return;
    }

    auto request = QDBusMessage::createMethodCall(service, QStringLiteral("/org/prataos/Installer1"),
                                                 service, QStringLiteral("Prepare"));
    request << deviceId << QVariant::fromValue(bytes);
    const auto generation = m_reviewGeneration;
    QElapsedTimer elapsed;
    elapsed.start();
    m_reviewPending = new QDBusPendingCallWatcher(m_bus.asyncCall(request, 15000), this);
    connect(m_reviewPending, &QDBusPendingCallWatcher::finished, this,
            [this, generation, elapsed, deviceId, bytes](QDBusPendingCallWatcher *watcher) {
        m_reviewPending = nullptr;
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (generation != m_reviewGeneration)
            return;
        if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("(ssstutass)")) {
            publishReview(QStringLiteral("unavailable"));
            return;
        }

        const auto argument = qvariant_cast<QDBusArgument>(reply.arguments().constFirst());
        QString planId, id, model, confirmation;
        QStringList layout;
        qulonglong size = 0, esp = 0;
        uint ttl = 0;
        argument.beginStructure();
        argument >> planId >> id >> model >> size >> ttl >> esp >> layout >> confirmation;
        argument.endStructure();
        const qint64 remaining = qint64(ttl) * 1000 - elapsed.elapsed();
        if (planId.isEmpty() || id != deviceId || size != bytes || esp == 0 || esp >= size ||
            layout.isEmpty() || confirmation.isEmpty() || ttl == 0 || remaining > std::numeric_limits<int>::max()) {
            publishReview(QStringLiteral("unavailable"));
            return;
        }
        if (remaining <= 0) {
            publishReview(QStringLiteral("expired"));
            return;
        }
        m_reviewTimer.start(static_cast<int>(remaining));
        publishReview(QStringLiteral("ready"), {{QStringLiteral("planId"), planId},
            {QStringLiteral("deviceId"), id}, {QStringLiteral("model"), model},
            {QStringLiteral("size"), dataSize(size)}, {QStringLiteral("esp"), dataSize(esp)},
            {QStringLiteral("layout"), layout}, {QStringLiteral("confirmation"), confirmation},
            {QStringLiteral("validForSeconds"), (remaining + 999) / 1000}});
    });
    publishReview(QStringLiteral("loading"));
}

void InventoryClient::startTest(const QString &confirmation)
{
    if (m_testPending || m_status != QStringLiteral("ready") || m_reviewStatus != QStringLiteral("ready"))
        return;
    if (m_reviewTimer.remainingTime() <= 0) {
        publishReview(QStringLiteral("expired"));
        return;
    }
    if (confirmation.isEmpty() || confirmation != m_review.value(QStringLiteral("confirmation")).toString())
        return;

    auto request = QDBusMessage::createMethodCall(service, QStringLiteral("/org/prataos/Installer1"),
                                                 service, QStringLiteral("StartTest"));
    request.setInteractiveAuthorizationAllowed(true);
    request << m_review.value(QStringLiteral("planId")).toString() << confirmation << true;
    // Allow time for the Polkit prompt and the signed, read-only preflight.
    m_testPending = new QDBusPendingCallWatcher(m_bus.asyncCall(request, 210000), this);
    connect(m_testPending, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *watcher) {
        if (watcher != m_testPending)
            return;
        m_testPending = nullptr;
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (reply.type() == QDBusMessage::ReplyMessage && reply.signature() == QStringLiteral("s")) {
            const auto status = reply.arguments().constFirst().toString();
            if (status == QStringLiteral("simulated") || status == QStringLiteral("cancelled")) {
                publishReview(status);
                return;
            }
        }

        switch (QDBusError(reply).type()) {
        case QDBusError::AccessDenied:
        case QDBusError::InvalidArgs:
            publishReview(QStringLiteral("rejected"));
            break;
        case QDBusError::NoReply:
        case QDBusError::Timeout:
        case QDBusError::TimedOut:
        case QDBusError::Disconnected:
        case QDBusError::ServiceUnknown:
            publish(QStringLiteral("unavailable"));
            publishReview(QStringLiteral("unconfirmed"));
            break;
        default:
            publishReview(QStringLiteral("failed"));
            break;
        }
    });
    // The review is single-use once we have sent it for authorization.
    publishReview(QStringLiteral("testing"));
}
