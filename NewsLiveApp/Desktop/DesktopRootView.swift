import SwiftUI
import NewsCore

private enum SidebarItem: Hashable {
    case home
    case channels
    case favorites
    case category(ChannelCategory)
    case settings
}

/// macOS 與 visionOS 雙欄即時直播介面（參考 012.tw/tool-tv）：左側原位播放器，右側電視台列表，點選即播不切換頁。
struct DesktopRootView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("historyEnabled") private var historyEnabled = false
    @State private var sidebarItem: SidebarItem? = .home
    @State private var showingAddChannel = false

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
            .navigationTitle("YouTubeNewsLive")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) {
                Label("透過 YouTube 官方播放器收看", systemImage: "play.rectangle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
        .tint(Color.newsRed)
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
        HStack(spacing: 0) {
            DesktopPlayerView(channel: store.activeChannel, availableChannels: visibleChannels)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(colorScheme == .dark ? Color.newsPlayerBackdrop : Color.newsBackground)

            Divider()

            stationSidebar
                .frame(minWidth: 310, idealWidth: 360, maxWidth: 400)
                .background(Color.newsSurface)
        }
        .navigationTitle(detailTitle)
        .searchable(text: $store.search, prompt: "搜尋頻道名稱")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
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

    private var stationSidebar: some View {
        VStack(spacing: 10) {
            if let error = store.catalogError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color.newsRed)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.newsRed.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }
            if !AppConfiguration.isConfigured {
                Label("YouTube 服務尚未設定，目前僅顯示目錄與收藏。", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.newsBackground, in: RoundedRectangle(cornerRadius: 10))
            }

            LiveSummaryBanner(
                totalCount: store.channels.count,
                liveCount: store.liveChannels.count,
                lastUpdated: store.latestUpdatedAt
            )

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { store.liveOnly.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(store.liveOnly ? .white : Color.newsLiveCoral)
                            .frame(width: 6, height: 6)
                        Text("僅看直播")
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(store.liveOnly ? .white : .primary)
                    .background(store.liveOnly ? Color.newsRed : Color.newsInput, in: Capsule())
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
                }
                .menuStyle(.borderlessButton)

                Spacer()

                Text("\(visibleChannels.count) 台")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if historyEnabled && !store.recentChannels.isEmpty && sidebarItem == .home {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("最近")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(Array(store.recentChannels.prefix(5))) { recent in
                            Button {
                                store.activeChannel = recent
                            } label: {
                                HStack(spacing: 4) {
                                    ChannelAvatar(channel: recent, url: store.thumbnailURL(for: recent), size: 16)
                                    Text(recent.name).font(.caption2).lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    store.activeChannel?.id == recent.id ? Color.newsRed.opacity(0.15) : Color.newsInput,
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Divider()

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
                        Divider().opacity(0.35)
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
        }
        .padding(14)
    }
}

private struct DesktopStationRow: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    let channel: ChannelSeed
    let isSelected: Bool
    let onSelect: () -> Void

    private var snapshot: ChannelSnapshot? { store.snapshots[channel.id] }
    private var liveVideo: LiveVideo? { snapshot?.videos.first }
    private var isLiveNow: Bool { snapshot?.isFresh == true && liveVideo != nil }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onSelect) {
                HStack(spacing: 10) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text(channel.category.localizedTitle)
                                .foregroundStyle(.secondary)
                            Text("·").foregroundStyle(.tertiary)
                            if store.loading.contains(channel.id) {
                                ProgressView().controlSize(.mini)
                                Text("查詢中…").foregroundStyle(.secondary)
                            } else if isLiveNow {
                                Circle().fill(Color.newsLiveCoral).frame(width: 6, height: 6)
                                Text(liveVideo?.viewerText ?? String(localized: "直播中"))
                                    .foregroundStyle(Color.newsLiveCoral)
                            } else {
                                Text(store.statusText(channel))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption2)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let liveVideo {
                        CachedAsyncImage(url: liveVideo.thumbnailURL, contentMode: .fill) {
                            Color.gray.opacity(0.15)
                        }
                        .frame(width: 72, height: 40)
                        .clipped()
                        .overlay(alignment: .bottomTrailing) {
                            LiveStatusPill(cached: snapshot?.isFresh != true).padding(2)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { store.toggleFavorite(channel) } label: {
                Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart")
                    .font(.subheadline)
                    .foregroundStyle(store.isFavorite(channel) ? Color.newsRed : Color.secondary)
                    .padding(6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.isFavorite(channel) ? "取消收藏\(channel.name)" : "收藏\(channel.name)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            isSelected
                ? (colorScheme == .dark ? Color.newsCyan.opacity(0.14) : Color.newsRed.opacity(0.08))
                : Color.clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(alignment: .leading) {
            if isSelected {
                RoundedRectangle(cornerRadius: 2)
                    .fill(colorScheme == .dark ? Color.newsCyan : Color.newsRed)
                    .frame(width: 3.5)
                    .padding(.vertical, 4)
            }
        }
    }
}
