import QtQuick
import QtTest
import "../navigation.js" as Nav

TestCase {
    name: "Navigation"
    readonly property var allowed: ["https://community.slateos.invalid", "https://account.slateos.invalid"]

    function test_chat_and_sign_in_stay_in_the_window() {
        compare(Nav.decide("https://community.slateos.invalid/", allowed), "stay");
        compare(Nav.decide("https://community.slateos.invalid/auth/callback#ticket=x", allowed), "stay");
        compare(Nav.decide("https://account.slateos.invalid/account/community/ticket?state=s", allowed), "stay");
        compare(Nav.decide("https://COMMUNITY.slateos.invalid:443/x", allowed), "stay");
    }

    function test_other_sites_go_to_the_browser() {
        compare(Nav.decide("https://slateos.invalid/", allowed), "browser");
        compare(Nav.decide("http://community.slateos.invalid/", allowed), "browser", "same host, plain http");
        compare(Nav.decide("https://community.slateos.invalid.evil.test/", allowed), "browser");
        compare(Nav.decide("https://evil.test/?u=https://community.slateos.invalid", allowed), "browser");
        
        compare(Nav.decide("https://community.slateos.invalid:8443/", allowed), "browser");
    }

    function test_what_is_not_a_web_page_is_refused() {
        compare(Nav.decide("file:///etc/passwd", allowed), "refuse");
        compare(Nav.decide("javascript:alert(1)", allowed), "refuse");
        compare(Nav.decide("data:text/html,<b>x</b>", allowed), "refuse");
        compare(Nav.decide("", allowed), "refuse");
        compare(Nav.decide("https://community.slateos.invalid@evil.test/", allowed), "refuse", "an address with a user name");
    }

    function test_files_from_the_chat_can_be_downloaded() {
        const home = "https://community.slateos.invalid";
        verify(Nav.mayDownload("https://community.slateos.invalid/_matrix/client/v1/media/download/slateos.invalid/abc", home));
        verify(Nav.mayDownload("blob:https://community.slateos.invalid/6f1c2d3e-0000-4000-8000-000000000000", home));
        verify(!Nav.mayDownload("https://evil.test/file.exe", home));
        verify(!Nav.mayDownload("blob:https://evil.test/6f1c2d3e", home));
        verify(!Nav.mayDownload("file:///etc/passwd", home));
        verify(!Nav.mayDownload("", home));
    }

    function test_addresses_from_the_command_line() {
        compare(Nav.setting(["qml", "--url=http://127.0.0.1:18790/"], "url", "https://d"), "http://127.0.0.1:18790");
        compare(Nav.setting(["--url=https://chat.example.test"], "url", "https://d"), "https://chat.example.test");
        compare(Nav.setting(["--url=http://chat.example.test"], "url", "https://d"), "https://d", "plain http off the loopback");
        compare(Nav.setting(["--url=file:///tmp/x"], "url", "https://d"), "https://d");
        compare(Nav.setting([], "url", "https://d"), "https://d");
    }
}
