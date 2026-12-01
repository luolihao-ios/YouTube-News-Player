import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var updates = UpdateChecker()
    @AppStorage("appearance") private var appearance = "dark"
    @AppStorage("historyEnabled") private var historyEnabled = false
    @AppStorage("playerConsent.v1") private var playerConsent = false
    @State private var confirmClear = false
    @State private var debugKey = ""
    @State private var debugFeedURL = ""
    @State private var keySaved = false
    @State private var clearingPlayerData = false
    @State private var hasYouTubeSession: Bool?
    @State private var showingSignIn = false

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        TVBrandMark(size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text("新聞").font(.title3.weight(.heavy)).foregroundStyle(theme.primaryText)
                                Text("直播").font(.title3.weight(.heavy)).foregroundStyle(theme.accent)
                            }
                            Text("全球時事・一眼掌握").font(.caption).foregroundStyle(theme.mutedText)
                        }
                    }
                    .padding(.vertical, 6)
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
                    Text("本 App 無需登入即可直接瀏覽與收看公開新聞直播。若您所在網路或代理環境遇到 YouTube 驗證提示，可選擇在此登入自有 Google 帳號；登入狀態僅儲存在本機播放器內，不會影響 Safari。")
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
                    Text("觀看記錄預設關閉，只儲存在本機；關閉時自動清除。撤回播放器同意後，下次播放將再次詢問。")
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

                    Button(clearingPlayerData ? "正在清除…" : "清除 YouTube 登入與播放資料") {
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

                Section("關於與隱私") {
                    NavigationLink("隱私與資料使用") { PrivacyView() }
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
                                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    } else {
                        LabeledContent("版本", value: "\(AppConfiguration.version)・尚未上架")
                    }
                }

                #if DEBUG && !STORE_SCREENSHOTS
                Section("開發設定（僅 Debug）") {
                    TextField("Cloudflare Worker 網址（選填）", text: $debugFeedURL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    SecureField("YouTube Data API Key", text: $debugKey)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button(keySaved ? "已儲存，點擊可再次更新" : "儲存並連線") {
                        UserDefaults.standard.set(debugKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "debugAPIKey")
                        UserDefaults.standard.set(debugFeedURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "debugFeedBaseURL")
                        keySaved = true
                        store.clearCache()
                        Task { await store.bootstrap() }
                    }
                    Text("正式版由開發者在建置設定中配置 API 或 Worker 網址，使用者不需要申請 Key。Debug 設定僅存於測試裝置。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                #endif

                Section {
                    Text("本 App 為獨立的新聞頻道整理工具，與 YouTube、Google 及各新聞媒體無隸屬關係。影音透過 YouTube 官方播放器提供。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background { TVAmbientBackground() }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                #if DEBUG && !STORE_SCREENSHOTS
                debugKey = UserDefaults.standard.string(forKey: "debugAPIKey") ?? ""
                debugFeedURL = UserDefaults.standard.string(forKey: "debugFeedBaseURL") ?? ""
                #endif
                Task {
                    hasYouTubeSession = await PlayerWebData.hasYouTubeSession()
                    await updates.checkOnSettingsOpen()
                }
            }
            .fullScreenCover(isPresented: $showingSignIn) {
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
                    #if DEBUG && !STORE_SCREENSHOTS
                    UserDefaults.standard.removeObject(forKey: "debugAPIKey")
                    UserDefaults.standard.removeObject(forKey: "debugFeedBaseURL")
                    debugKey = ""
                    debugFeedURL = ""
                    keySaved = false
                    #endif
                }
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

struct PrivacyView: View {
    var body: some View {
        List {
            Section("本機資料") {
                Text("收藏頻道、外觀偏好和播放同意保存在本機。最近觀看預設不記錄，啟用後僅保留最近 20 個頻道，可隨時關閉或清除。App 沒有自有帳號登入、廣告 SDK 或自有分析追蹤。")
            }
            Section("YouTube / Google") {
                Text("頻道、縮略圖和直播資料透過 YouTube Data API 與 Google 圖片服務載入。這些網路連線會向服務提供者傳送 IP 位址與必要請求資訊。")
                Text("播放由 YouTube 官方嵌入式播放器提供；若您主動選擇登入，登入流程僅在播放器內直接與 Google / YouTube 進行。App 會在此裝置保存播放所需的網站資料，可於設定清除。YouTube / Google 依其服務條款與隱私政策處理 IP 位址、裝置、Cookie 及播放互動等資訊。")
                Text("Safari 的 YouTube 登入與驗證資料不會匯入本 App；清除 App 的播放資料也不會登出 Safari。")
                Text("播放診斷日誌僅保存在本機，不含 Cookie、Token 或 API Key。只有自行使用「匯出播放診斷」分享時，檔案才會傳給您選擇的接收者。")
                Text("App 不提取媒體地址、不下載影音、不跳過或遮蔽廣告。播放可用性、廣告及地區限制由 YouTube 和內容提供者控制。")
                Link("YouTube 服務條款", destination: URL(string: "https://www.youtube.com/t/terms")!)
                Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
            }
            Section("刪除與控制") {
                Text("可在設定清除 YouTube 播放資料、清除所有本機資料或撤回載入播放器的同意。清除播放資料或撤回同意時會停止播放並移除本 App 的 WebKit Cookie 與網站資料。刪除 App 亦會移除其本機資料。API 資料快取最長保留 24 小時。第三方所處理的資料請依 Google 隱私政策管理。")
            }
        }
        .navigationTitle("隱私與資料使用")
        .navigationBarTitleDisplayMode(.inline)
    }
}
