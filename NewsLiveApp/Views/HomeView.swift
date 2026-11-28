import SwiftUI
import NewsCore

private enum LiveFilterScope: Hashable {
    case all
    case favorites
    case category(ChannelCategory)

    var title: String {
        switch self {
        case .all: return String(localized: "全部")
        case .favorites: return String(localized: "收藏")
        case .category(let category): return category.localizedTitle
        }
    }

    var category: ChannelCategory? {
        if case .category(let cat) = self { return cat }
        return nil
    }
}

/// 參考 012.tw/tool-tv 設計的即時直播首頁：上方播放器，下方電視台列表，點選即播不彈窗。
struct HomeView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("historyEnabled") private var historyEnabled = false
    @State private var scope: LiveFilterScope = .all
    @State private var showingAddChannel = false
    @State private var isFullscreen = false
    @State private var isNativeFullscreen = false
    @State private var isLandscapeGeometry = false

    private var scopedChannels: [ChannelSeed] {
        let source: [ChannelSeed]
        switch scope {
        case .all:
            source = store.channels
        case .favorites:
            source = store.favoriteChannels
        case .category(let category):
            source = ChannelFilter.apply(store.channels, query: "", category: category)
        }
        return store.orderedChannels(source)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let landscape = geometry.size.width > geometry.size.height
                let isSplit = sizeClass == .regular || landscape
                let layout = isSplit
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: isFullscreen ? 0 : 16))
                    : AnyLayout(VStackLayout(spacing: isFullscreen ? 0 : 10))

                VStack(spacing: 0) {
                    if !isFullscreen {
                        header
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 8)
                    }

                    let splitListWidth = min(max(geometry.size.width * 0.38, 320), 400)
                    let playerContainerSize: CGSize = {
                        if isFullscreen {
                            return geometry.size
                        } else if isSplit {
                            return CGSize(width: max(200, geometry.size.width - splitListWidth - 48), height: geometry.size.height)
                        } else {
                            return CGSize(width: max(200, geometry.size.width - 28), height: geometry.size.height)
                        }
                    }()

                    layout {
                        PlayerView(
                            channel: store.activeChannel,
                            availableChannels: scopedChannels,
                            compact: !isSplit && !isFullscreen,
                            containerSize: playerContainerSize,
                            isFullscreen: $isFullscreen,
                            isNativeFullscreen: $isNativeFullscreen
                        )
                        .padding(.horizontal, isFullscreen ? 0 : (isSplit ? 0 : 14))
                        .frame(
                            maxWidth: isFullscreen ? .infinity : nil,
                            maxHeight: isFullscreen ? .infinity : nil
                        )

                        if !isFullscreen {
                            stationListPanel(split: isSplit)
                                .frame(width: isSplit ? splitListWidth : nil)
                        }
                    }
                    .padding(.horizontal, (!isFullscreen && isSplit) ? 16 : 0)
                }
                .onAppear { isLandscapeGeometry = landscape }
                .onChange(of: geometry.size) { _, newSize in
                    let nextLandscape = newSize.width > newSize.height
                    if nextLandscape != isLandscapeGeometry {
                        isLandscapeGeometry = nextLandscape
                    }
                }
            }
            .background(
                isFullscreen
                    ? Color.newsPlayerBackdrop
                    : (colorScheme == .dark ? Color.newsPlayerBackdrop : Color.newsSurface)
            )
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(isFullscreen ? .hidden : .visible, for: .tabBar)
            .statusBarHidden(isFullscreen)
            .onChange(of: isLandscapeGeometry) { _, landscape in
                guard OrientationController.isPhone, store.activeChannel != nil, !isNativeFullscreen else { return }
                if landscape != isFullscreen {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        isFullscreen = landscape
                    }
                }
            }
            .onChange(of: store.activeChannel?.id) { _, id in
                if id == nil && isFullscreen {
                    isFullscreen = false
                    OrientationController.unlockAll()
                }
            }
            .onDisappear {
                if isFullscreen {
                    isFullscreen = false
                    OrientationController.unlockAll()
                }
            }
            .task(id: scope) {
                if let category = scope.category {
                    await store.refreshCategoryIfNeeded(category)
                }
            }
            .sheet(isPresented: $showingAddChannel) {
                AddChannelSheet { input, category in
                    _ = try await store.addCustomChannel(input: input, category: category)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.newsRed)
            VStack(alignment: .leading, spacing: 1) {
                Text("新聞直播")
                    .font(.title3.bold())
                Text("YouTube 官方播放器")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showingAddChannel = true
            } label: {
                Image(systemName: "plus.circle")
                    .font(.title3)
            }
            .accessibilityLabel("新增頻道")
            Button {
                Task { await store.refresh(Array(scopedChannels.prefix(4)), force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.body.weight(.medium))
            }
            .disabled(!store.loading.isEmpty || !AppConfiguration.isConfigured)
            .accessibilityLabel("更新直播")
        }
        .foregroundStyle(.primary)
    }

    private func stationListPanel(split: Bool) -> some View {
        VStack(spacing: 8) {
            if let message = store.catalogError {
                MessageCard(symbol: "exclamationmark.triangle", title: String(localized: "無法載入頻道"), message: message)
                    .padding(.horizontal, split ? 0 : 14)
            }
            if !AppConfiguration.isConfigured {
                setupBanner
                    .padding(.horizontal, split ? 0 : 14)
            }

            LiveSummaryBanner(
                totalCount: store.channels.count,
                liveCount: store.liveChannels.count,
                lastUpdated: store.latestUpdatedAt
            )
            .padding(.horizontal, split ? 0 : 14)

            filterBar(horizontalPadding: split ? 0 : 14)

            ScrollView {
                LazyVStack(spacing: 0) {
                    if historyEnabled && !store.recentChannels.isEmpty && scope == .all {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("最近觀看")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ForEach(Array(store.recentChannels.prefix(5))) { recent in
                                    Button {
                                        store.activeChannel = recent
                                    } label: {
                                        HStack(spacing: 5) {
                                            ChannelAvatar(channel: recent, url: store.thumbnailURL(for: recent), size: 18)
                                            Text(recent.name).font(.caption).lineLimit(1)
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(
                                            store.activeChannel?.id == recent.id
                                                ? Color.newsRed.opacity(0.15)
                                                : Color.newsInput,
                                            in: Capsule()
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, split ? 0 : 14)
                            .padding(.bottom, 6)
                        }
                    }

                    ForEach(scopedChannels) { channel in
                        LiveStationRow(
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
                            ShareLink(item: channel.channelURL)
                            Link("在 YouTube 開啟", destination: channel.channelURL)
                            if store.isCustomChannel(channel) {
                                Button("移除自訂頻道", systemImage: "trash", role: .destructive) {
                                    store.removeCustomChannel(channel)
                                }
                            }
                        }
                        Divider().opacity(0.35).padding(.leading, 62)
                    }

                    if scopedChannels.isEmpty {
                        ContentUnavailableView(
                            store.liveOnly ? "目前無直播中的頻道" : "此分類暫無頻道",
                            systemImage: store.liveOnly ? "dot.radiowaves.left.and.right" : "tv",
                            description: Text(store.liveOnly ? "可關閉「僅看直播」顯示全部電視台。" : "可點擊右上角「+」加入 YouTube 頻道。")
                        )
                        .padding(.vertical, 32)
                    }

                    HStack(spacing: 5) {
                        Image(systemName: "play.rectangle.fill").foregroundStyle(Color.newsRed)
                        Text("影音與直播資訊來自 YouTube").foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                    .padding(.top, 14)
                    .padding(.bottom, 28)
                }
            }
            .refreshable {
                await store.refresh(Array(scopedChannels.prefix(4)), force: true)
            }
        }
        .background(
            split ? Color.newsBackground.opacity(0.55) : Color.clear,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    private func filterBar(horizontalPadding: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                scopeChip(.all)
                scopeChip(.favorites)
                ForEach(ChannelCategory.allCases) { cat in
                    scopeChip(.category(cat))
                }

                Divider().frame(height: 18)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.liveOnly.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(store.liveOnly ? .white : Color.newsLiveCoral)
                            .frame(width: 6, height: 6)
                        Text("僅看直播")
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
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
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                        Text(store.sortOrder.localizedTitle)
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .foregroundStyle(.primary)
                    .background(Color.newsInput, in: Capsule())
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 2)
        }
    }

    private func scopeChip(_ item: LiveFilterScope) -> some View {
        let selected = scope == item
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) { scope = item }
        } label: {
            Text(item.title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? .white : .primary)
                .background(selected ? Color.newsRed : Color.newsInput, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var setupBanner: some View {
        Button { store.selectedTab = .settings } label: {
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                Text("服務尚未設定，完成 YouTube API 設定後即可收看")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2)
            }
            .foregroundStyle(.secondary)
            .padding(10)
            .background(Color.newsBackground, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

/// 012.tw/tool-tv 風格電視台列表列：左側選中色條、整合台標、狀態點、右側縮略圖與收藏。
private struct LiveStationRow: View {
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
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 38)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            Text(channel.category.localizedTitle)
                                .foregroundStyle(.secondary)
                            Text("·")
                                .foregroundStyle(.tertiary)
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
                        .frame(width: 80, height: 45)
                        .clipped()
                        .overlay(alignment: .bottomTrailing) {
                            LiveStatusPill(cached: snapshot?.isFresh != true)
                                .padding(3)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { store.toggleFavorite(channel) } label: {
                Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart")
                    .font(.subheadline)
                    .foregroundStyle(store.isFavorite(channel) ? Color.newsRed : .secondary)
                    .frame(width: 30, height: 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.isFavorite(channel) ? "取消收藏 \(channel.name)" : "收藏 \(channel.name)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            isSelected
                ? (colorScheme == .dark ? Color.newsCyan.opacity(0.14) : Color.newsRed.opacity(0.08))
                : Color.clear
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(colorScheme == .dark ? Color.newsCyan : Color.newsRed)
                    .frame(width: 3.5)
            }
        }
    }
}
