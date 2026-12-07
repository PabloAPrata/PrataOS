#pragma once

#include "operationmonitor.h"
#include <QByteArrayView>
#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QElapsedTimer>
#include <QObject>
#include <QTimer>
#include <QVariantMap>

// One client per installation, in explicit QA or production mode.
class InstallClient final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantMap review READ review NOTIFY changed)
    Q_PROPERTY(QStringList phases READ phases NOTIFY changed)
    Q_PROPERTY(QString errorCode READ errorCode NOTIFY changed)
public:
    explicit InstallClient(const QDBusConnection &bus, QObject *parent = nullptr);
    QString status() const;
    QVariantMap review() const { return m_review; }
    const OperationMonitor &monitor() const { return m_monitor; }
    QStringList phases() const { return m_monitor.phases(); }
    QString errorCode() const { return m_monitor.errorCode(); }
    Q_INVOKABLE bool prepare(const QString &device, qulonglong size, const QString &hostname, const QString &user, const QString &fullName, const QString &keyboard);
    Q_INVOKABLE bool applyKeyboard(int index);
    Q_INVOKABLE void discardReview();
    Q_INVOKABLE bool startFromUi(const QString &confirmation, const QString &userPassword, const QString &rootPassword);
    bool start(const QString &confirmation, QByteArrayView userPassword, QByteArrayView rootPassword);

signals:
    void changed();

private:
    QString currentOwner() const;
    void publish(QString status);
    QDBusConnection m_bus;
    QDBusServiceWatcher m_service;
    OperationMonitor m_monitor;
    QTimer m_expiry;
    QElapsedTimer m_elapsed;
    QString m_owner;
    QString m_state = QStringLiteral("idle");
    QVariantMap m_review;
    qint64 m_ttlMs = 0;
    bool m_discard = false;
};
