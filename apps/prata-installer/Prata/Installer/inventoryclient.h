#pragma once

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantMap>

class QDBusPendingCallWatcher;

class InventoryClient final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantMap snapshot READ snapshot NOTIFY changed)
    Q_PROPERTY(QString reviewStatus READ reviewStatus NOTIFY reviewChanged)
    Q_PROPERTY(QVariantMap review READ review NOTIFY reviewChanged)

public:
    explicit InventoryClient(const QDBusConnection &bus, QObject *parent = nullptr, bool autoStart = true);

    QString status() const { return m_status; }
    QVariantMap snapshot() const { return m_snapshot; }
    QString reviewStatus() const { return m_reviewStatus; }
    QVariantMap review() const { return m_review; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void prepare(const QString &deviceId);
    Q_INVOKABLE void clearReview();
    Q_INVOKABLE void startTest(const QString &confirmation);

signals:
    void changed();
    void reviewChanged();

private:
    void publish(QString status, QVariantMap snapshot = {});
    void publishReview(QString status, QVariantMap review = {});

    QDBusConnection m_bus;
    bool m_autoStart;
    QDBusServiceWatcher m_service;
    QDBusPendingCallWatcher *m_pending = nullptr;
    QString m_status = QStringLiteral("loading");
    QVariantMap m_snapshot;
    QDBusPendingCallWatcher *m_reviewPending = nullptr;
    QDBusPendingCallWatcher *m_testPending = nullptr;
    quint64 m_reviewGeneration = 0;
    QTimer m_reviewTimer;
    QString m_reviewStatus = QStringLiteral("idle");
    QVariantMap m_review;
};
