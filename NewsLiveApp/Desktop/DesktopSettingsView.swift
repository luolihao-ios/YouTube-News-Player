import SwiftUI

struct DesktopSettingsView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var updates = UpdateChecker()
    @AppStorage("appearance") private var appearance = "dark"
    @AppStorage("historyEnabled") private var historyEnabled = false
    @AppStorage("playerConsent.v1") private var playerConsent = false
    @State private var confirmClear = false
    @State private var clearingPlayerData = false
    @State private var hasYouTubeSession: Bool?
    @State private var showingSignIn = false

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    TVBrandMark(size: 60)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Text("新聞").font(.title2.weight(.heavy)).foregroundStyle(theme.primaryText)
                            Text("直播").font(.title2.weight(.heavy)).foregroundStyle(theme.accent)
                            Text("· YouTubeNewsLive").font(.subheadline.weight(.medium)).foregroundStyle(theme.mutedText)
                        }
                        Text("全球時事・一眼掌握").font(.subheadline).foregroundStyle(theme.mutedText)
                    }
                }
                .padding(.vertical, 10)
            }

            Section {
                HStack {
                    Text("Google / YouTube 帳號（選用）")
                    Spacer()
                    if let hasYouTubeSession {
                        Text(hasYouTubeSession ? "已登入" : "未登入（遊客觀看）")
                            .foregroundStyle(hasYouTubeSession ? theme.statusOKText : theme.mutedText)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                Button(hasYouTubeSession == true ? "重新登入 Google 帳號" : "使用 Google 帳號登入") {
                    showingSignIn = true
                }
                if hasYouTubeSession == true {
                    Button("登出並清除播放資料", role: .destructive) {
                        clearPlayerData(signOutAfter: true)
                    }
                    .disabled(clearingPlayerData)
                }
            } header: {
                Text("帳號與播放會話")
            } footer: {
                Text("本 App 無需登入即可瀏覽並收看公開新聞直播。若您的網路或代理環境觸發 YouTube 驗證，可選用此處登入自有 Google 帳號；登入狀態僅保存在本 App 播放器內，不與 Safari 共用。")
            }

            Section {
                Picker("外觀", selection: $appearance) {
                    Text("深色").tag("dark")
                    Text("跟隨系統").tag("system")
                    Text("淺色").tag("light")
                }
                Toggle("保存最近觀看", isOn: $historyEnabled)
                    .onChange(of: historyEnabled) { _, enabled in if !enabled { store.clearHistory() } }
                if playerConsent {
                    Button("撤回 YouTube 播放同意") {
                        playerConsent = false
                        clearPlayerData()
                    }
                } else {
                    LabeledContent("YouTube 播放器", value: "首次播放時確認")
                }
            } header: {
                Text("使用偏好")
            } footer: {
                Text("觀看記錄預設關閉，只保存在本機。關閉後會清除記錄；撤回同意後，播放器會停止並在下次播放時再次詢問。")
            }

            Section("本機資料") {
                Button("清除最近觀看") {
                    store.clearHistory()
                    store.showToast(String(localized: "已清除最近觀看"))
                }
                .disabled(store.library.recent.isEmpty)

                Button("清除頻道快取") {
                    store.clearCache()
                    store.showToast(String(localized: "已清除頻道快取"))
                }

                Button(clearingPlayerData ? "正在清除…" : "清除 YouTube 播放資料") {
                    clearPlayerData()
                }
                .disabled(clearingPlayerData)

                ShareLink(item: PlaybackDiagnostics.shared.fileURL) {
                    Label("匯出播放診斷", systemImage: "square.and.arrow.up")
                }

                Button("清除播放診斷") {
                    PlaybackDiagnostics.shared.clear()
                    store.showToast(String(localized: "已清除播放診斷"))
                }

                Text("播放診斷僅保存在本機，不含 Cookie、Token 或 API Key。可自行選擇是否分享。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("清除所有本機資料", role: .destructive) { confirmClear = true }
            }

            Section("隱私與支援") {
                NavigationLink("隱私與資料使用") { DesktopPrivacyView() }
                Link("YouTube 服務條款", destination: URL(string: "https://www.youtube.com/t/terms")!)
                Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
                if let url = AppConfiguration.privacyURL { Link("完整隱私政策", destination: url) }
                if let url = AppConfiguration.supportURL { Link("聯絡與支援", destination: url) }
                if let url = updates.storeURL {
                    Link(destination: url) {
                        HStack {
                            Text("版本").foregroundStyle(.primary)
                            Spacer()
                            if updates.newerVersion != nil {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(theme.accent)
                                    .accessibilityLabel("有新版本")
                            }
                            Text(AppConfiguration.version).foregroundStyle(.secondary)
                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    LabeledContent("版本", value: "\(AppConfiguration.version)・尚未上架")
                }
            }

            Section {
                Text("本 App 為獨立的新聞頻道整理工具，與 YouTube、Google 及各新聞媒體無隸屬關係。影音、廣告與播放控制由 YouTube 官方播放器提供。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { TVAmbientBackground() }
        .navigationTitle("設定")
        .task {
            hasYouTubeSession = await PlayerWebData.hasYouTubeSession()
            await updates.checkOnSettingsOpen()
        }
        .sheet(isPresented: $showingSignIn) {
            YouTubeSignInView {
                hasYouTubeSession = true
                store.markSignedIn()
            }
        }
        .confirmationDialog("清除收藏、觀看記錄、快取、YouTube 播放資料與播放同意？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清除所有本機資料", role: .destructive) {
                store.clearAllLocalData { appearance = "dark" }
                historyEnabled = false
                playerConsent = false
                clearPlayerData(clearDiagnostics: true, signOutAfter: true)
            }
        }
    }

    private func clearPlayerData(clearDiagnostics: Bool = false, signOutAfter: Bool = false) {
        if clearDiagnostics { PlaybackDiagnostics.shared.clear() }
        guard !clearingPlayerData else { return }
        clearingPlayerData = true
        Task {
            await PlayerWebData.clear()
            if clearDiagnostics { PlaybackDiagnostics.shared.clear() }
            hasYouTubeSession = await PlayerWebData.hasYouTubeSession()
            clearingPlayerData = false
            if signOutAfter {
                store.markSignedOut()
            } else {
                store.showToast(String(localized: "已清除 YouTube 播放資料"))
            }
        }
    }
}

private struct DesktopPrivacyView: View {
    var body: some View {
        Form {
            Section("本機資料") {
                Text("收藏、外觀偏好及播放同意保存在本機。最近觀看預設不記錄，啟用後最多保留 20 個頻道，可隨時清除。本 App 沒有帳號登入、自有廣告 SDK 或分析追蹤。")
            }
            Section("YouTube / Google") {
                Text("頻道、縮圖及直播資料透過 YouTube Data API 與 Google 圖片服務取得。這些連線會向服務提供者傳送 IP 位址及必要的請求資訊。")
                Text("同意後才會載入官方 YouTube IFrame Player。YouTube / Google 可能處理裝置、Cookie 及播放互動等資訊。同意後在本 App 保存 YouTube 播放 Cookie 與網站資料，可在設定清除；不與 Safari 共用登入。")
                Text("播放診斷日誌僅保存在本機，不含 Cookie、Token 或 API Key。只有自行使用「匯出播放診斷」分享時，檔案才會傳給您選擇的接收者。")
                Text("App 不提取媒體地址、不下載影音、不跳過或遮蔽廣告。播放可用性、地區限制、畫質、字幕與全螢幕功能由官方播放器和內容提供者控制。")
                Link("YouTube 服務條款", destination: URL(string: "https://www.youtube.com/t/terms")!)
                Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
            }
            Section("資料控制") {
                Text("可在設定清除 YouTube 播放資料、清除所有本機資料或撤回播放同意。清除播放資料或撤回同意時會停止播放並移除本 App 的 WebKit Cookie 與網站資料。API 快取最長保留 24 小時。第三方資料請依 Google 隱私政策管理。")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("隱私與資料使用")
    }
}
