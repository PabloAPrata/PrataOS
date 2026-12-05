#include <QAccessible>
#include <QDir>
#include <QIcon>
#include <QImage>
#include <QQuickStyle>
#include <QQmlContext>
#include <QQmlEngine>
#include <QVariantMap>
#include <QtQuickTest>

#include <algorithm>
#include <cstdlib>

class TestSetup final : public QObject
{
    Q_OBJECT

public slots:
    void applicationAvailable()
    {
        QQuickStyle::setStyle(QStringLiteral("Basic"));
        QIcon::setFallbackThemeName(QStringLiteral("breeze"));
    }

    void qmlEngineAvailable(QQmlEngine *engine)
    {
        const auto directory = [](const char *variable) {
            const auto value = qEnvironmentVariable(variable);
            const auto canonical = value.isEmpty() ? QString() : QDir(value).canonicalPath();
            return canonical.isEmpty() ? value : canonical;
        };
        engine->rootContext()->setContextProperty(QStringLiteral("captureDirectory"),
                                                  directory("PRATA_CAPTURE_DIR"));
        engine->rootContext()->setContextProperty(QStringLiteral("goldenDirectory"),
                                                  directory("PRATA_GOLDEN_DIR"));
        engine->rootContext()->setContextProperty(QStringLiteral("goldenCheck"), this);
    }

    QString compareCapture(const QString &name, const QString &referenceDir, const QString &captureDir)
    {
        const QString fileName = name + QStringLiteral(".png");
        const auto reference = QImage(QDir(referenceDir).filePath(fileName)).convertToFormat(QImage::Format_RGB32);
        const auto capture = QImage(QDir(captureDir).filePath(fileName)).convertToFormat(QImage::Format_RGB32);
        if (reference.isNull() || capture.isNull())
            return QStringLiteral("Reference or capture missing: %1").arg(fileName);
        if (reference.size() != capture.size())
            return QStringLiteral("Different image dimensions: %1").arg(fileName);

        constexpr int channelTolerance = 12;
        qsizetype changed = 0;
        for (int y = 0; y < reference.height(); ++y) {
            const auto *expected = reinterpret_cast<const QRgb *>(reference.constScanLine(y));
            const auto *actual = reinterpret_cast<const QRgb *>(capture.constScanLine(y));
            for (int x = 0; x < reference.width(); ++x) {
                const auto delta = std::max({
                    std::abs(qRed(expected[x]) - qRed(actual[x])),
                    std::abs(qGreen(expected[x]) - qGreen(actual[x])),
                    std::abs(qBlue(expected[x]) - qBlue(actual[x]))
                });
                changed += delta > channelTolerance;
            }
        }
        const auto allowed = qsizetype(reference.width()) * reference.height() / 1000;
        if (changed > allowed)
            return QStringLiteral("%1: %2 pixels differ, maximum %3").arg(fileName).arg(changed).arg(allowed);
        return {};
    }

    QVariantMap accessibleField(QObject *field) const
    {
        const auto *interface = QAccessible::queryAccessibleInterface(field);
        if (!interface || !interface->isValid())
            return {};
        const auto state = interface->state();
        return {{QStringLiteral("name"), interface->text(QAccessible::Name)},
                {QStringLiteral("description"), interface->text(QAccessible::Description)},
                {QStringLiteral("editable"), interface->role() == QAccessible::EditableText && state.editable},
                {QStringLiteral("focusable"), bool(state.focusable)},
                {QStringLiteral("password"), bool(state.passwordEdit)}};
    }
};

QUICK_TEST_MAIN_WITH_SETUP(prata_installer, TestSetup)

#include "main.moc"
