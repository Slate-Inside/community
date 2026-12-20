// Slate Community on the desktop: the chat page in its own window, with its
// own saved sign-in. Loaded by the desktop launcher.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtWebEngine
import "navigation.js" as Nav

ApplicationWindow {
    id: win
    width: 1100
    height: 720
    minimumWidth: 420
    minimumHeight: 360
    visible: !Qt.application.arguments.includes("--background") || !desktop.hasTray()
    title: "Slate Community"
    color: "#111111"

    readonly property string home: Nav.setting(Qt.application.arguments, "url", "https://community.slateinside.com")
    readonly property string account: Nav.setting(Qt.application.arguments, "account", "https://account.slateinside.com")
    readonly property var allowed: [home, account]
    property bool failed: false
    property var notifications: ({})
    property var slateAccount: null
    property bool awaitingDesktopTicket: false

    function deliverDesktopTicket(ticket) {
        if (!win.awaitingDesktopTicket)
            return;
        win.awaitingDesktopTicket = false;
        const js = "window.__slateDesktopTicket && window.__slateDesktopTicket(" + JSON.stringify(ticket || "") + ");";
        view.runJavaScript(js);
    }

    function initSlateAccountBridge() {
        try {
            const bridge = Qt.createQmlObject(
                'import QtQuick\n' +
                'import org.slate.account\n' +
                'QtObject {\n' +
                '  readonly property bool signedIn: SlateAccount.signedIn\n' +
                '  signal ticketReady(string ticket)\n' +
                '  function request(state) { SlateAccount.requestCommunityTicket(state); }\n' +
                '  property var conn: Connections {\n' +
                '    target: SlateAccount\n' +
                '    function onCommunityTicketReady(t) { ticketReady(t); }\n' +
                '  }\n' +
                '}',
                win,
                "slateAccountBridge"
            );
            bridge.ticketReady.connect(function(ticket) {
                win.deliverDesktopTicket(ticket);
            });
            win.slateAccount = bridge;
        } catch (e) {
            win.slateAccount = null;
        }
    }

    function reveal() {
        showNormal();
        raise();
        requestActivate();
    }

    onClosing: function (event) {
        if (desktop.hasTray()) {
            event.accepted = false;
            hide();
        } else {
            Qt.quit();
        }
    }

    Connections {
        target: desktop
        function onShowWindow() { win.reveal(); }
        function onNotificationClicked(id) {
            const notification = win.notifications[id];
            if (!notification)
                return;
            win.reveal();
            notification.click();
        }
        function onNotificationClosed(id) {
            const notification = win.notifications[id];
            if (notification) {
                delete win.notifications[id];
                notification.close();
            }
        }
    }
    readonly property bool fr: Qt.locale().name.substring(0, 2) === "fr"

    // Disk-based only once it has a name: switched here, before the first
    // page, so the sign-in is saved and survives a restart.
    Component.onCompleted: {
        // a screen too small for the page: the window opens maximized
        if (visible && (width > Screen.desktopAvailableWidth * 0.9 || height > Screen.desktopAvailableHeight * 0.9))
            showMaximized()
        profile.offTheRecord = false;
        if (profile.httpUserAgent.indexOf("SlateCommunityDesktop") === -1)
            profile.httpUserAgent = profile.httpUserAgent + " SlateCommunityDesktop";
        win.initSlateAccountBridge();
        const notifications = profile.queryPermission(win.home, WebEnginePermission.Notifications);
        if (notifications.state === WebEnginePermission.Ask)
            notifications.grant();
        view.url = win.home + "/cinny/";
    }

    Shortcut {
        sequence: StandardKey.Quit
        onActivated: Qt.quit()
    }

    Shortcut {
        sequence: "Ctrl+W"
        onActivated: win.close()
    }

    // Its own saved sign-in, apart from any browser.
    WebEngineProfile {
        id: profile
        storageName: "slate-community"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        httpCacheType: WebEngineProfile.DiskHttpCache

        // Without this handler every download is dropped: files go to Downloads.
        onDownloadRequested: function (download) {
            if (!Nav.mayDownload(download.url, win.home)) {
                download.cancel();
                return;
            }
            download.accept();
            download.isFinishedChanged.connect(function () {
                if (download.state === WebEngineDownloadRequest.DownloadCompleted)
                    desktop.notify(win.fr ? "Téléchargement terminé" : "Download complete", download.downloadFileName);
            });
        }

        onPresentNotification: function (notification) {
            if (Nav.origin(notification.origin) !== Nav.origin(win.home)) {
                notification.close();
                return;
            }
            const id = desktop.notify(notification.title, notification.message);
            if (!id) {
                notification.close();
                return;
            }
            win.notifications[id] = notification;
            notification.closed.connect(function () {
                if (win.notifications[id]) {
                    delete win.notifications[id];
                    desktop.closeNotification(id);
                }
            });
            notification.show();
        }
    }

    WebEngineView {
        id: view
        anchors.fill: parent
        profile: profile
        backgroundColor: "#111111"
        settings.javascriptCanOpenWindows: false
        settings.localContentCanAccessRemoteUrls: false
        settings.localContentCanAccessFileUrls: false
        settings.pluginsEnabled: false
        settings.screenCaptureEnabled: true
        settings.playbackRequiresUserGesture: false

        onNavigationRequested: function (request) {
            if (!request.isMainFrame)
                return;
            var urlStr = String(request.url);
            if (urlStr.indexOf("slate-community-auth://ticket?") === 0) {
                request.action = WebEngineNavigationRequest.IgnoreRequest;
                var m = /[?&]state=([A-Za-z0-9_-]{16,128})/.exec(urlStr);
                if (m && win.slateAccount && win.slateAccount.signedIn) {
                    win.awaitingDesktopTicket = true;
                    win.slateAccount.request(decodeURIComponent(m[1]));
                } else {
                    win.awaitingDesktopTicket = true;
                    win.deliverDesktopTicket("");
                }
                return;
            }
            var where = Nav.decide(request.url, win.allowed);
            if (where === "stay")
                return;
            request.action = WebEngineNavigationRequest.IgnoreRequest;
            if (where === "browser")
                Qt.openUrlExternally(request.url);
        }
        onNewWindowRequested: function (request) {
            if (Nav.decide(request.requestedUrl, []) === "browser")
                Qt.openUrlExternally(request.requestedUrl);
        }
        onPermissionRequested: function (permission) {
            if (Nav.origin(permission.origin) === Nav.origin(win.home)
                    && (permission.permissionType === WebEnginePermission.Notifications
                        || permission.permissionType === WebEnginePermission.MediaAudioCapture
                        || permission.permissionType === WebEnginePermission.MediaVideoCapture
                        || permission.permissionType === WebEnginePermission.MediaAudioVideoCapture
                        || permission.permissionType === WebEnginePermission.DesktopVideoCapture
                        || permission.permissionType === WebEnginePermission.DesktopAudioVideoCapture))
                permission.grant();
            else
                permission.deny();
        }
        onLoadingChanged: function (info) {
            if (info.status === WebEngineLoadingInfo.LoadFailedStatus
                    && info.errorDomain !== WebEngineLoadingInfo.NoErrorDomain
                    && !(info.errorDomain === WebEngineLoadingInfo.HttpStatusCodeDomain && info.errorCode >= 400 && info.errorCode < 500))
                win.failed = true;
            else if (info.status === WebEngineLoadingInfo.LoadSucceededStatus)
                win.failed = false;
        }
        onTitleChanged: win.title = title ? title : "Slate Community"
    }

    Rectangle {
        anchors.fill: parent
        visible: win.failed
        color: "#111111"
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 14
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: win.fr ? "Slate Community est injoignable pour le moment." : "Slate Community can't be reached right now."
                color: "#f2f2f2"
                font.pixelSize: 18
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: win.fr ? "Vérifiez votre connexion, puis réessayez." : "Check your connection, then try again."
                color: "#a8a9aa"
            }
            Button {
                Layout.alignment: Qt.AlignHCenter
                text: win.fr ? "Réessayer" : "Try again"
                onClicked: { win.failed = false; view.url = win.home + "/cinny/"; view.reload(); }
            }
        }
    }
}
