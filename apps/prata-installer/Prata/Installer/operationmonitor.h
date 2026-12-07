#pragma once

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QStringList>
#include <QTimer>

class QDBusPendingCallWatcher;

// Read-only monitor for a single accepted operation. The owner must come
// from the trusted StartInstall reply, on the same D-Bus connection.
class OperationMonitor final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QStringList phases READ phases NOTIFY changed)
    Q_PROPERTY(QString errorCode READ errorCode NOTIFY changed)
public:
    explicit OperationMonitor(const QDBusConnection &bus, QObject *parent = nullptr);
    QString status() const { return m_status; }
    QStringList phases() const { return m_phases; }
    QString errorCode() const { return m_errorCode; }
    bool track(const QString &operationId, const QString &uniqueOwner);

signals:
    void changed();

private:
    void poll();
    void loseOutcome();
    void finish(QString status, QStringList phases, QString code);
    QDBusConnection m_bus;
    QDBusServiceWatcher m_service;
    QTimer m_timer;
    QDBusPendingCallWatcher *m_pending = nullptr;
    QString m_id;
    QString m_owner;
    QString m_status = QStringLiteral("idle");
    QStringList m_phases;
    QString m_errorCode;
};
