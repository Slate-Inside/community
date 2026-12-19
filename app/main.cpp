#include <QApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QElapsedTimer>
#include <QFile>
#include <QIcon>
#include <QMenu>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <qtwebenginequickglobal.h>

namespace {
constexpr auto service = "com.slateos.Community";
constexpr auto objectPath = "/com/slateos/Community";
constexpr auto notifications = "org.freedesktop.Notifications";
constexpr auto notificationsPath = "/org/freedesktop/Notifications";
constexpr auto pingSoundPath = "/usr/share/slate-community/ping.wav";
}

class Desktop : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "com.slateos.Community")

public:
    Desktop()
        : tray(QIcon::fromTheme("slate-community")),
          notifier(notifications, notificationsPath, notifications, QDBusConnection::sessionBus())
    {
        menu.addAction(tr("Open Slate Community"), this, &Desktop::Activate);
        menu.addAction(tr("Quit"), qApp, &QApplication::quit);
        tray.setToolTip(tr("Slate Community"));
        tray.setContextMenu(&menu);
        tray.show();
        connect(&tray, &QSystemTrayIcon::activated, this, [this](auto reason) {
            if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick)
                Activate();
        });

        auto bus = QDBusConnection::sessionBus();
        bus.connect(notifications, notificationsPath, notifications, "ActionInvoked",
                    this, SLOT(actionInvoked(uint,QString)));
        bus.connect(notifications, notificationsPath, notifications, "NotificationClosed",
                    this, SLOT(notificationFinished(uint,uint)));
    }

    Q_INVOKABLE bool hasTray() const { return QSystemTrayIcon::isSystemTrayAvailable(); }

    Q_INVOKABLE void playPing()
    {
        if (lastPing.isValid() && lastPing.elapsed() < 800)
            return;
        if (!QFile::exists(pingSoundPath))
            return;
        lastPing.start();
        const QString pwPlay = QStandardPaths::findExecutable("pw-play");
        if (!pwPlay.isEmpty()) {
            QProcess::startDetached(pwPlay, {pingSoundPath});
            return;
        }
        const QString paPlay = QStandardPaths::findExecutable("paplay");
        if (!paPlay.isEmpty())
            QProcess::startDetached(paPlay, {pingSoundPath});
    }

    Q_INVOKABLE uint notify(const QString &title, const QString &body)
    {
        playPing();
        if (!notifier.isValid())
            return 0;
        QVariantMap hints{
            {"desktop-entry", "slate-community"},
            {"category", "im.received"},
            {"urgency", QVariant::fromValue<uchar>(1)},
        };
        if (QFile::exists(pingSoundPath))
            hints.insert("sound-file", QString::fromLatin1(pingSoundPath));
        const QStringList actions{"default", tr("Open")};
        const QDBusReply<uint> reply = notifier.call(
            "Notify", "Slate Community", uint(0), "slate-community",
            title.toHtmlEscaped(), body.toHtmlEscaped(), actions, hints, 7000);
        return reply.isValid() ? reply.value() : 0;
    }

    Q_INVOKABLE void closeNotification(uint id)
    {
        notifier.asyncCall("CloseNotification", id);
    }

public slots:
    Q_SCRIPTABLE void Activate() { emit showWindow(); }

signals:
    void showWindow();
    void notificationClicked(uint id);
    void notificationClosed(uint id);

private slots:
    void actionInvoked(uint id, const QString &action)
    {
        if (action == "default")
            emit notificationClicked(id);
    }

    void notificationFinished(uint id, uint) { emit notificationClosed(id); }

private:
    QMenu menu;
    QSystemTrayIcon tray;
    QDBusInterface notifier;
    QElapsedTimer lastPing;
};

int main(int argc, char *argv[])
{
    QtWebEngineQuick::initialize();
    QApplication app(argc, argv);
    app.setApplicationName("slate-community");
    app.setDesktopFileName("slate-community");
    app.setQuitOnLastWindowClosed(false);

    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && !bus.registerService(service)) {
        if (!app.arguments().contains("--background")) {
            QDBusInterface running(service, objectPath, service, bus);
            const auto result = running.call("Activate");
            return result.type() == QDBusMessage::ErrorMessage ? 1 : 0;
        }
        return 0;
    }

    Desktop desktop;
    bus.registerObject(objectPath, &desktop, QDBusConnection::ExportScriptableSlots);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("desktop", &desktop);
    engine.load(QUrl::fromLocalFile("/usr/share/slate-community/slate-community.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}

#include "main.moc"
