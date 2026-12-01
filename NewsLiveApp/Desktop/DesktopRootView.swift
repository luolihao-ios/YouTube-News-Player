import SwiftUI
import NewsCore

private enum SidebarItem: Hashable {
    case home
    case channels
    case favorites
    case category(ChannelCategory)
    case settings
}

/// macOS 與 visionOS 雙欄即時直播介面（參考 012.tw/tool-tv 液態玻璃設計）：
/// 深海午夜背景、上方品牌標題橫幅、左側原位播放器玻璃卡片、右側電視台清單面板，點選即播不切換頁。
struct DesktopRootView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("historyEnabled") private var historyEnabled = false
    @State private var sidebarItem: SidebarItem? = .home
    @State private var showingAddChannel = false
    @State private var showingSignIn = false

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    private var baseChannels: [ChannelSeed] {
        let source = store.selectedTab == .favorites ? store.favoriteChannels : store.channels
        return ChannelFilter.apply(source, query: store.search, category: store.selectedCategory)
    }

    private var visibleChannels: [ChannelSeed] {
        store.orderedChannels(baseChannels)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $sidebarItem) {
                Section {
                    Label("即時直播", systemImage: "play.tv").tag(SidebarItem.home)
                    Label("所有頻道", systemImage: "square.grid.2x2").tag(SidebarItem.channels)
                    Label("我的收藏", systemImage: "heart").tag(SidebarItem.favorites)
                }
                Section("探索分類") {
                    ForEach(ChannelCategory.allCases) { category in
                        Label(category.localizedTitle, systemImage: category.symbol)
                            .tag(SidebarItem.category(category))
                    }
                }
                Section {
                    Label("設定", systemImage: "gearshape").tag(SidebarItem.settings)
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("新聞直播")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    TVBrandMark(size: 20)
                    Text("YouTube 官方播放器")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(14)
            }
        } detail: {
            if sidebarItem == .settings || store.selectedTab == .settings {
                DesktopSettingsView()
            } else {
                liveWorkspace
            }
        }
        .overlay(alignment: .top) {
            if let message = store.toastMessage {
                ToastBanner(message: message)
                    .padding(.top, 12)
            }
        }
        .tint(Color.tvCyan)
        .onChange(of: sidebarItem) { _, item in
            guard let item else { return }
            switch item {
            case .home:
                store.selectedTab = .home
                store.selectedCategory = nil
                store.search = ""
            case .channels:
                store.selectedTab = .channels
                store.selectedCategory = nil
                store.search = ""
            case .favorites:
                store.selectedTab = .favorites
                store.selectedCategory = nil
                store.search = ""
            case .category(let category):
                store.selectedTab = .channels
                store.selectedCategory = category
                store.search = ""
                Task { await store.refreshCategoryIfNeeded(category) }
            case .settings:
                store.selectedTab = .settings
            }
        }
        .onChange(of: store.selectedTab) { _, tab in
            switch tab {
            case .home:
                if sidebarItem != .home { sidebarItem = .home }
            case .channels:
                if let cat = store.selectedCategory {
                    sidebarItem = .category(cat)
                } else {
                    sidebarItem = .channels
                }
            case .favorites:
                sidebarItem = .favorites
            case .settings:
                sidebarItem = .settings
            }
        }
        .sheet(isPresented: $showingAddChannel) {
            AddChannelSheet { input, category in
                _ = try await store.addCustomChannel(input: input, category: category)
            }
        }
        .sheet(isPresented: $showingSignIn) {
            YouTubeSignInView {
                store.markSignedIn()
            }
        }
        .task { await store.bootstrap() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.expireCache()
            } else {
                PlayerSession.pauseCurrent()
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            if scenePhase == .active { store.expireCache() }
        }
    }

    private var detailTitle: String {
        switch sidebarItem {
        case .favorites: return String(localized: "我的收藏")
        case .category(let cat): return cat.localizedTitle
        case .channels: return String(localized: "所有頻道")
        default: return String(localized: "即時直播")
        }
    }

    private var liveWorkspace: some View {
        ZStack {
            TVAmbientBackground()

            VStack(spacing: 14) {
                heroHeader

                HStack(alignment: .top, spacing: 14) {
                    DesktopPlayerView(channel: store.activeChannel, availableChannels: visibleChannels)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    stationSidebar
                        .frame(minWidth: 310, idealWidth: 360, maxWidth: 400)
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(16)
        }
        .navigationTitle(detailTitle)
        .searchable(text: $store.search, prompt: "搜尋頻道名稱")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if store.authState != .signedIn {
                    Button {
                        showingSignIn = true
                    } label: {
                        Label("Google 登入", systemImage: "person.crop.circle")
                    }
                }

                Button {
                    showingAddChannel = true
                } label: {
                    Label("新增頻道", systemImage: "plus")
                }

                Button {
                    Task { await store.refresh(Array(visibleChannels.prefix(4)), force: true) }
                } label: {
                    Label("更新直播", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!store.loading.isEmpty || !AppConfiguration.isConfigured)
            }
        }
    }

    /// 對應 012.tw/tool-tv 的頂部液態玻璃標題橫幅（.tv-hero）
    private var heroHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            TVBrandMark(size: 38)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text("新聞")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(theme.primaryText)
                    Text("直播")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(theme.accent)
                    Text("·")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(theme.mutedText)
                    Text(detailTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.primaryText.opacity(0.9))
                }
                Text("點選右側頻道立即收看，影音一律由 YouTube 官方播放器提供，不轉存亦不重播。")
                    .font(.caption)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if store.authState != .signedIn {
                Button {
                    showingSignIn = true
                } label: {
                    Text("登入")
                }
                .buttonStyle(TVCapsuleActionStyle(compact: true))
                .accessibilityLabel("使用 Google 帳號登入")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            LinearGradient(
                colors: theme.heroGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(theme.heroBorder, lineWidth: 1)
        }
    }

    /// 對應 012.tw/tool-tv 右側液態玻璃頻道列表卡片（.tvx-side）
    private var stationSidebar: some View {
        VStack(spacing: 10) {
            if let error = store.catalogError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(theme.errorText)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.errorBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(theme.errorBorder, lineWidth: 1)
                    }
            }
            if !AppConfiguration.isConfigured {
                Label("YouTube 服務尚未設定，目前僅顯示目錄與收藏。", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(theme.mutedText)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.chipBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            LiveSummaryBanner(
                totalCount: store.channels.count,
                liveCount: store.liveChannels.count,
                listedCount: visibleChannels.count,
                lastUpdated: store.latestUpdatedAt
            )

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { store.liveOnly.toggle() }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(theme.liveDotColor)
                            .frame(width: 6, height: 6)
                        Text("僅看直播")
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(store.liveOnly ? theme.actionText : theme.mutedText)
                    .background(store.liveOnly ? theme.actionBg : theme.chipBg, in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(store.liveOnly ? theme.actionBorder : theme.chipBorder, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)

                Menu {
                    ForEach(ChannelSortOrder.allCases) { option in
                        Button {
                            store.sortOrder = option
                        } label: {
                            if store.sortOrder == option {
                                Label(option.localizedTitle, systemImage: "checkmark")
                            } else {
                                Text(option.localizedTitle)
                            }
                        }
                    }
                } label: {
                    Label(store.sortOrder.localizedTitle, systemImage: "arrow.up.arrow.down")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.mutedText)
                }
                .menuStyle(.borderlessButton)

                Spacer()

                Text("\(visibleChannels.count) 台")
                    .font(.caption2)
                    .foregroundStyle(theme.mutedText)
            }

            if historyEnabled && !store.recentChannels.isEmpty && sidebarItem == .home {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("最近")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.mutedText)
                        ForEach(Array(store.recentChannels.prefix(5))) { recent in
                            Button {
                                store.activeChannel = recent
                            } label: {
                                HStack(spacing: 5) {
                                    ChannelAvatar(channel: recent, url: store.thumbnailURL(for: recent), size: 16)
                                    Text(recent.name)
                                        .font(.caption2)
                                        .foregroundStyle(theme.primaryText)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    store.activeChannel?.id == recent.id ? theme.selectedRowBg : theme.chipBg,
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule()
                                        .stroke(store.activeChannel?.id == recent.id ? theme.actionBorder : theme.chipBorder, lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visibleChannels) { channel in
                        DesktopStationRow(
                            channel: channel,
                            isSelected: store.activeChannel?.id == channel.id
                        ) {
                            store.activeChannel = channel
                        }
                        .contextMenu {
                            Button(store.isFavorite(channel) ? "取消收藏" : "加入收藏",
                                   systemImage: store.isFavorite(channel) ? "heart.slash" : "heart") {
                                store.toggleFavorite(channel)
                            }
                            if store.selectedTab == .favorites,
                               let index = store.favoriteChannels.firstIndex(where: { $0.id == channel.id }) {
                                Button("移到最前", systemImage: "arrow.up.to.line") {
                                    store.moveFavorites(from: IndexSet(integer: index), to: 0)
                                }
                                .disabled(index == 0)
                            }
                            ShareLink(item: channel.channelURL)
                            Link("在 YouTube 開啟", destination: channel.channelURL)
                            if store.isCustomChannel(channel) {
                                Button("移除自訂頻道", systemImage: "trash", role: .destructive) {
                                    store.removeCustomChannel(channel)
                                }
                            }
                        }

                        if channel.id != visibleChannels.last?.id {
                            Rectangle()
                                .fill(theme.rowDivider)
                                .frame(height: 1)
                        }
                    }

                    if visibleChannels.isEmpty {
                        ContentUnavailableView(
                            store.selectedTab == .favorites && store.search.isEmpty ? "尚未收藏頻道" : "沒有符合的頻道",
                            systemImage: store.selectedTab == .favorites ? "heart" : "magnifyingglass",
                            description: Text("調整搜尋或篩選條件，或點擊頻道旁的愛心加入收藏。")
                        )
                        .padding(.vertical, 40)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(theme.listBorder, lineWidth: 1)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(theme.accent)
                    .frame(width: 5, height: 5)
                Text("直播狀態由 YouTube Data API 定期更新。")
                    .font(.caption2)
                    .foregroundStyle(theme.mutedText)
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)
    }
}

/// 012.tw/tool-tv 風格桌面／空間電視台列表列（對應 .tvx-ch）：
/// 左側青色選中條、天青淡紫方塊台標、頻道名與「分類 · YouTube  ● 直播中」，簡潔無縮略圖方塊。
private struct DesktopStationRow: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    let channel: ChannelSeed
    let isSelected: Bool
    let onSelect: () -> Void

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }
    private var snapshot: ChannelSnapshot? { store.snapshots[channel.id] }
    private var liveVideo: LiveVideo? { snapshot?.videos.first }
    private var isLiveNow: Bool { snapshot?.isFresh == true && liveVideo != nil }

    var body: some View {
        HStack(spacing: 9) {
            Button(action: onSelect) {
                HStack(spacing: 9) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 28)

                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? theme.accent : theme.primaryText)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text("\(channel.category.localizedTitle) · YouTube")
                                .foregroundStyle(theme.mutedText)

                            if store.loading.contains(channel.id) {
                                ProgressView().controlSize(.mini)
                            } else if isLiveNow {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(theme.liveDotColor)
                                        .frame(width: 6, height: 6)
                                    Text(liveVideo?.viewerText ?? String(localized: "直播中"))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(theme.liveDotColor)
                                }
                            } else {
                                Text(store.statusText(channel))
                                    .foregroundStyle(theme.mutedText.opacity(0.85))
                            }
                        }
                        .font(.caption2)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { store.toggleFavorite(channel) } label: {
                Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart")
                    .font(.caption)
                    .foregroundStyle(store.isFavorite(channel) ? theme.accent : theme.mutedText.opacity(0.75))
                    .padding(6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.isFavorite(channel) ? "取消收藏\(channel.name)" : "收藏\(channel.name)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(isSelected ? theme.selectedRowBg : Color.clear)
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(theme.selectedBar)
                    .frame(width: 3)
            }
        }
    }
}
