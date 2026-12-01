"""固定無強制登入牆的啟動入口、原位播放頁與可選內嵌 Google 登入的連接，實際播放仍須用真機驗證。"""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


def source(path):
    return (ROOT / path).read_text(encoding="utf-8")


class IPhoneLoginFlowTests(unittest.TestCase):
    def test_app_entry_launches_directly_without_blocking_sign_in_gate(self):
        app = source("NewsLiveApp/NewsLiveApp.swift")
        self.assertNotIn("SignInGateView", app)
        self.assertFalse((ROOT / "NewsLiveApp/Shared/SignInGateView.swift").exists())
        self.assertIn("RootView()", app)
        self.assertIn("DesktopRootView()", app)
        self.assertIn("store.checkAuthSession()", app)

    def test_optional_google_sign_in_remains_accessible_on_all_platforms(self):
        home = source("NewsLiveApp/Views/HomeView.swift")
        self.assertIn("YouTubeSignInView", home)
        self.assertIn("store.markSignedIn()", home)

        settings = source("NewsLiveApp/Views/SettingsView.swift")
        self.assertIn("使用 Google 帳號登入", settings)
        self.assertIn("YouTubeSignInView", settings)

        desktop_root = source("NewsLiveApp/Desktop/DesktopRootView.swift")
        self.assertIn("YouTubeSignInView", desktop_root)
        self.assertIn("store.markSignedIn()", desktop_root)

        desktop_settings = source("NewsLiveApp/Desktop/DesktopSettingsView.swift")
        self.assertIn("使用 Google 帳號登入", desktop_settings)
        self.assertIn("YouTubeSignInView", desktop_settings)

    def test_inline_player_and_playback_entry_use_app_owned_sign_in(self):
        root = source("NewsLiveApp/Views/RootView.swift")
        self.assertNotIn(".fullScreenCover(item: $store.activeChannel)", root)

        home = source("NewsLiveApp/Views/HomeView.swift")
        self.assertIn("PlayerView(", home)

        player = source("NewsLiveApp/Views/PlayerView.swift")
        self.assertIn("await PlayerWebData.hasYouTubeSession()", player)
        self.assertIn("YouTubeSignInView {", player)
        self.assertIn("hasSession = true", player)

        sign_in = source("NewsLiveApp/Playback/YouTubeSignInView.swift")
        self.assertIn("configuration.websiteDataStore = PlayerWebData.store", sign_in)
        self.assertNotIn("UIApplication.shared.open", sign_in)
        self.assertNotIn("userContentController.add", sign_in)

    def test_signed_in_ios_player_loads_official_embed_in_shared_store(self):
        self.assertIn("signedIn: hasSession", source("NewsLiveApp/Views/PlayerView.swift"))
        player = source("NewsLiveApp/Playback/YouTubeWebView.swift")
        self.assertIn("configuration.websiteDataStore = PlayerWebData.store", player)
        self.assertIn("webView.load(config.embedRequest)", player)
        self.assertIn('"direct_media_playing"', player)

    def test_official_player_login_tap_and_loading_state_stay_in_app(self):
        player = source("NewsLiveApp/Playback/YouTubeWebView.swift")
        self.assertIn("action.navigationType == .linkActivated, let onSignInRequested", player)
        self.assertIn("onSignInRequested: showSignIn", source("NewsLiveApp/Views/PlayerView.swift"))
        sign_in = source("NewsLiveApp/Playback/YouTubeSignInView.swift")
        self.assertIn("didStartProvisionalNavigation", sign_in)
        self.assertIn('"youtube_sign_in_timeout"', sign_in)
        self.assertIn("NSURLErrorFailingURLErrorKey", sign_in)


if __name__ == "__main__":
    unittest.main()
