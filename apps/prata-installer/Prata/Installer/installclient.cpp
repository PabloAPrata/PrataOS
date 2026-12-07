#include "installclient.h"
#include "credentialmemfd.h"
#include <QByteArray>

#include <QDBusArgument>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QRegularExpression>
#include <QUuid>
#include <utility>

namespace {
const auto service = QStringLiteral("org.prataos.Installer1");
const auto path = QStringLiteral("/org/prataos/Installer1");
const QStringList expectedLayout = {QStringLiteral("gpt"), QStringLiteral("fat32"),
    QStringLiteral("btrfs"), QStringLiteral("@root"), QStringLiteral("@home"),
    QStringLiteral("@games"), QStringLiteral("@ai"), QStringLiteral("@render"),
    QStringLiteral("@cache"), QStringLiteral("@snapshots"), QStringLiteral("@swap")};
bool canonicalUuid(const QString &id)
{
    const QUuid uuid(id);
    return !uuid.isNull() && uuid.toString(QUuid::WithoutBraces) == id;
}
bool matches(const QString &value, const QString &pattern)
{
    return QRegularExpression(pattern).match(value).hasMatch();
}
}

InstallClient::InstallClient(const QDBusConnection &bus, QObject *parent)
    : QObject(parent), m_bus(bus), m_service(service, bus, QDBusServiceWatcher::WatchForOwnerChange),
      m_monitor(bus)
{
    m_expiry.setSingleShot(true);
    m_expiry.setTimerType(Qt::PreciseTimer);
    connect(&m_expiry, &QTimer::timeout, this, [this] {
        if (m_state == QStringLiteral("ready")) publish(QStringLiteral("expired"));
    });
    connect(&m_monitor, &OperationMonitor::changed, this, &InstallClient::changed);
    connect(&m_service, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &owner) {
        if (owner == m_owner || m_owner.isEmpty()) return;
        if (m_state == QStringLiteral("preparing")) m_discard = true;
        else if (m_state == QStringLiteral("ready")) publish(QStringLiteral("unavailable"));
        else if (m_state == QStringLiteral("starting")) publish(QStringLiteral("indeterminate"));
    });
}

QString InstallClient::status() const
{
    return m_state == QStringLiteral("accepted") ? m_monitor.status() : m_state;
}

void InstallClient::publish(QString status)
{
    m_state = std::move(status);
    if (m_state != QStringLiteral("ready")) {
        m_expiry.stop();
        m_review.clear();
    }
    emit changed();
}

QString InstallClient::currentOwner() const
{
    // Bounded local bus-daemon lookup, never auto-start the service. The actual
    // PrepareInstall/StartInstall calls remain asynchronous.
    auto call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("GetNameOwner"));
    call << service;
    const auto reply = m_bus.call(call, QDBus::Block, 1000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("s") ||
        reply.arguments().size() != 1) return {};
    const auto owner = reply.arguments().constFirst().toString();
    return matches(owner, QStringLiteral(R"(\A:[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)+\z)")) ? owner : QString{};
}

bool InstallClient::prepare(const QString &device, qulonglong size, const QString &hostname, const QString &user, const QString &fullName, const QString &keyboard)
{
    if (m_state != QStringLiteral("idle") && m_state != QStringLiteral("ready") &&
        m_state != QStringLiteral("expired") && m_state != QStringLiteral("unavailable") &&
        m_state != QStringLiteral("rejected")) return false;
    // Device is a single persistent-link name, not a path. The Engine rechecks eligibility.
    const bool validName = !fullName.isEmpty() && fullName.size() <= 60 && fullName == fullName.trimmed()
        && !fullName.contains(u':') && !fullName.contains(u',')
        && !fullName.contains(QRegularExpression(QStringLiteral(R"([\x00-\x1f\x7f-\x9f])")));
    if (!validName || !QStringList{QStringLiteral("br"), QStringLiteral("us"), QStringLiteral("us-intl")}.contains(keyboard) || device.isEmpty() || device == QStringLiteral(".") || device == QStringLiteral("..") ||
        device.contains(u'/') || device.contains(u'\0') || size == 0 ||
        !matches(hostname, QStringLiteral(R"(\A[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\z)")) ||
        user == QStringLiteral("root") ||
        !matches(user, QStringLiteral(R"(\A[a-z_][a-z0-9_-]{0,30}\z)"))) {
        publish(QStringLiteral("unavailable"));
        return false;
    }
    m_owner = currentOwner();
    if (m_owner.isEmpty()) { publish(QStringLiteral("unavailable")); return false; }
    m_discard = false;
    auto call = QDBusMessage::createMethodCall(m_owner, path, service, QStringLiteral("PrepareInstall"));
    call.setAutoStartService(false);
    call << device << QVariant::fromValue(size) << hostname << user << fullName << keyboard;
    m_elapsed.start();
    auto *pending = new QDBusPendingCallWatcher(m_bus.asyncCall(call, 15000), this);
    connect(pending, &QDBusPendingCallWatcher::finished, this,
            [this, device, size, hostname, user, fullName, keyboard](QDBusPendingCallWatcher *watcher) {
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (m_discard) { publish(QStringLiteral("idle")); return; }
        if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("(ssstutass)") ||
            reply.arguments().size() != 1 || currentOwner() != m_owner) {
            publish(QStringLiteral("unavailable")); return;
        }
        const auto arg = qvariant_cast<QDBusArgument>(reply.arguments().constFirst());
        QString plan, id, model, confirmation;
        QStringList layout;
        qulonglong bytes = 0, esp = 0;
        uint ttl = 0;
        arg.beginStructure();
        arg >> plan >> id >> model >> bytes >> ttl >> esp >> layout >> confirmation;
        arg.endStructure();
        const auto expectedConfirmation = QStringLiteral("FORMATAR %1 %2").arg(device, QString::number(size));
        if (!canonicalUuid(plan) || id != device || bytes != size || esp != 2ULL * 1024 * 1024 * 1024 ||
            esp >= size || ttl == 0 || ttl > 120 || layout != expectedLayout || confirmation != expectedConfirmation) {
            publish(QStringLiteral("unavailable")); return;
        }
        m_ttlMs = qint64(ttl) * 1000;
        const auto remaining = m_ttlMs - m_elapsed.elapsed();
        if (remaining <= 0) { publish(QStringLiteral("expired")); return; }
        m_review = {{QStringLiteral("planId"), plan}, {QStringLiteral("deviceId"), id},
            {QStringLiteral("model"), model}, {QStringLiteral("sizeBytes"), QVariant::fromValue(bytes)},
            {QStringLiteral("espBytes"), QVariant::fromValue(esp)}, {QStringLiteral("layout"), layout},
            {QStringLiteral("confirmation"), confirmation}, {QStringLiteral("hostname"), hostname},
            {QStringLiteral("user"), user}, {QStringLiteral("fullName"), fullName}, {QStringLiteral("keyboard"), keyboard}, {QStringLiteral("validForSeconds"), (remaining + 999) / 1000}};
        m_expiry.start(static_cast<int>(remaining));
        publish(QStringLiteral("ready"));
    });
    publish(QStringLiteral("preparing"));
    return true;
}

bool InstallClient::applyKeyboard(int index)
{
    if (index < 0 || index > 2) return false;
    const auto bus = QDBusConnection::sessionBus();
    auto call = [](const QString &method) {
        auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.keyboard"),
            QStringLiteral("/Layouts"), QStringLiteral("org.kde.KeyboardLayouts"), method);
        message.setAutoStartService(false);
        return message;
    };
    const auto list = bus.call(call(QStringLiteral("getLayoutsList")), QDBus::Block, 1500);
    if (list.type() != QDBusMessage::ReplyMessage || list.signature() != QStringLiteral("a(sss)")
        || list.arguments().size() != 1) return false;
    const auto arg = qvariant_cast<QDBusArgument>(list.arguments().constFirst());
    QStringList names;
    arg.beginArray();
    while (!arg.atEnd()) {
        QString shortName, displayName, longName;
        arg.beginStructure();
        arg >> shortName >> displayName >> longName;
        arg.endStructure();
        names.append(displayName);
    }
    arg.endArray();
    if (names != QStringList{QStringLiteral("BR"), QStringLiteral("US"), QStringLiteral("INT")}) return false;
    const auto current = bus.call(call(QStringLiteral("getLayout")), QDBus::Block, 1500);
    if (current.type() == QDBusMessage::ReplyMessage && current.signature() == QStringLiteral("u")
        && current.arguments().constFirst().toUInt() == static_cast<uint>(index)) return true;
    auto set = call(QStringLiteral("setLayout"));
    set << static_cast<uint>(index);
    const auto reply = bus.call(set, QDBus::Block, 1500);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != QStringLiteral("b")
        || !reply.arguments().constFirst().toBool()) return false;
    const auto active = bus.call(call(QStringLiteral("getLayout")), QDBus::Block, 1500);
    return active.type() == QDBusMessage::ReplyMessage && active.signature() == QStringLiteral("u")
        && active.arguments().constFirst().toUInt() == static_cast<uint>(index);
}

void InstallClient::discardReview()
{
    if (m_state == QStringLiteral("preparing")) m_discard = true;
    else if (m_state == QStringLiteral("ready") || m_state == QStringLiteral("expired") ||
             m_state == QStringLiteral("unavailable") || m_state == QStringLiteral("rejected"))
        publish(QStringLiteral("idle"));
}

bool InstallClient::startFromUi(const QString &confirmation, const QString &userPassword, const QString &rootPassword)
{
    // Wipe our UTF-8 buffers on every return path. Qt/QML may retain internal
    // QString copies; this is not a guarantee of full process-memory erasure.
    struct TemporarySecret {
        QByteArray bytes;
        ~TemporarySecret() {
            volatile char *data = bytes.data();
            for (qsizetype i = 0; i < bytes.size(); ++i) data[i] = 0;
        }
    };
    TemporarySecret user{userPassword.toUtf8()}, root{rootPassword.toUtf8()};
    return start(confirmation, QByteArrayView(user.bytes), QByteArrayView(root.bytes));
}

bool InstallClient::start(const QString &confirmation, QByteArrayView userPassword, QByteArrayView rootPassword)
{
    if (m_state != QStringLiteral("ready")) return false;
    if (m_elapsed.elapsed() >= m_ttlMs) { publish(QStringLiteral("expired")); return false; }
    if (confirmation != m_review.value(QStringLiteral("confirmation")).toString()) return false;
    if (currentOwner() != m_owner) { publish(QStringLiteral("unavailable")); return false; }
    if (m_elapsed.elapsed() >= m_ttlMs) { publish(QStringLiteral("expired")); return false; }
    const auto fd = Prata::createCredentialMemfd(m_bus, userPassword, rootPassword);
    if (!fd.isValid()) return false;
    // No password copies stored in the client. Only the sealed fd crosses D-Bus.
    const auto plan = m_review.value(QStringLiteral("planId")).toString();
    auto call = QDBusMessage::createMethodCall(m_owner, path, service, QStringLiteral("StartInstall"));
    call.setAutoStartService(false);
    call.setInteractiveAuthorizationAllowed(true);
    call << plan << confirmation << true << QVariant::fromValue(fd);
    auto *pending = new QDBusPendingCallWatcher(m_bus.asyncCall(call, 210000), this);
    connect(pending, &QDBusPendingCallWatcher::finished, this,
            [this, plan](QDBusPendingCallWatcher *watcher) {
        const auto reply = watcher->reply();
        watcher->deleteLater();
        if (m_state != QStringLiteral("starting")) return;
        if (reply.type() == QDBusMessage::ReplyMessage && reply.signature() == QStringLiteral("s") &&
            reply.arguments().size() == 1) {
            const auto id = reply.arguments().constFirst().toString();
            if (id != plan && currentOwner() == m_owner && canonicalUuid(id)) {
                m_state = QStringLiteral("accepted");
                if (m_monitor.track(id, m_owner)) return;
            }
        } else if (reply.type() == QDBusMessage::ErrorMessage &&
                   (QDBusError(reply).type() == QDBusError::AccessDenied ||
                    QDBusError(reply).type() == QDBusError::InvalidArgs)) {
            publish(QStringLiteral("rejected")); return;
        }
        // Ambiguous response: never retry, even if no operation id was delivered.
        publish(QStringLiteral("indeterminate"));
    });
    publish(QStringLiteral("starting"));
    return true;
}
