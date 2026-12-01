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

/// 參考 012.tw/tool-tv 液態玻璃設計的即時直播首頁：深海午夜背景、上方／左側播放器卡片、下方／右側電視台列表，點選即播不彈窗。
struct HomeView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("historyEnabled") private var historyEnabled = false
    @State private var scope: LiveFilterScope = .all
    @State private var showingAddChannel = false
    @State private var showingSignIn = false
    @State private var isFullscreen = false
    @State private var isNativeFullscreen = false
    @State private var isLandscapeGeometry = false
    @State private var isExpandedCanvas = false

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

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
                let expandedCanvas = sizeClass == .regular || min(geometry.size.width, geometry.size.height) >= 500
                let isSplit = (expandedCanvas && geometry.size.width >= 600) || (!expandedCanvas && landscape)
                let layout = isSplit
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: isFullscreen ? 0 : 14))
                    : AnyLayout(VStackLayout(spacing: isFullscreen ? 0 : 12))

                VStack(spacing: 0) {
                    if !isFullscreen {
                        topHeader
                    }

                    let splitListWidth = min(max(geometry.size.width * 0.36, 260), 380)
                    let playerContainerSize: CGSize = {
                        if isFullscreen {
                            return geometry.size
                        } else if isSplit {
                            // 扣除外距 16*2 + 欄距 14 + 播放器卡片內距 12*2
                            return CGSize(width: max(200, geometry.size.width - splitListWidth - 70), height: geometry.size.height)
                        } else {
                            // 扣除外距 14*2 + 播放器卡片內距 12*2
                            return CGSize(width: max(200, geometry.size.width - 52), height: geometry.size.height)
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
                                .padding(.horizontal, isSplit ? 0 : 14)
                                .padding(.bottom, 12)
                        }
                    }
                    .padding(.top, isFullscreen ? 0 : 12)
                    .padding(.horizontal, (!isFullscreen && isSplit) ? 16 : 0)
                }
                .onAppear {
                    isLandscapeGeometry = landscape
                    isExpandedCanvas = expandedCanvas
                }
                .onChange(of: geometry.size) { _, newSize in
                    let nextLandscape = newSize.width > newSize.height
                    let nextExpanded = sizeClass == .regular || min(newSize.width, newSize.height) >= 500
                    if nextExpanded != isExpandedCanvas {
                        isExpandedCanvas = nextExpanded
                    }
                    if nextLandscape != isLandscapeGeometry {
                        isLandscapeGeometry = nextLandscape
                    }
                }
            }
            .background {
                if isFullscreen {
                    Color.tvVideoWell.ignoresSafeArea()
                } else {
                    TVAmbientBackground()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(isFullscreen ? .hidden : .visible, for: .tabBar)
            .statusBarHidden(isFullscreen)
            .onChange(of: isExpandedCanvas) { _, expanded in
                if expanded {
                    OrientationController.unlockAll()
                    if isFullscreen {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            isFullscreen = false
                        }
                    }
                }
            }
            .onChange(of: isLandscapeGeometry) { _, landscape in
                guard !isExpandedCanvas, OrientationController.isCompactPhoneWindow, store.activeChannel != nil, !isNativeFullscreen else { return }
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
            .fullScreenCover(isPresented: $showingSignIn) {
                YouTubeSignInView {
                    store.markSignedIn()
                }
            }
        }
    }

    /// 對應 012.tw/tool-tv 的頂部半透明導覽列（.nh-top）
    private var topHeader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TVBrandMark(size: 32)
                HStack(spacing: 4) {
                    Text("新聞")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(theme.primaryText)
                    Text("直播")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(theme.accent)
                }
                Spacer(minLength: 6)

                if store.authState != .signedIn {
                    Button {
                        showingSignIn = true
                    } label: {
                        Text("登入")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.actionText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(theme.actionBg, in: Capsule())
                            .overlay {
                                Capsule().stroke(theme.actionBorder, lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("使用 Google 帳號登入")
                }

                Button {
                    showingAddChannel = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.primaryText)
                        .frame(width: 32, height: 32)
                        .background(theme.chipBg, in: Circle())
                        .overlay {
                            Circle().stroke(theme.chipBorder, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新增頻道")

                Button {
                    Task { await store.refresh(Array(scopedChannels.prefix(4)), force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.primaryText)
                        .frame(width: 32, height: 32)
                        .background(theme.chipBg, in: Circle())
                        .overlay {
                            Circle().stroke(theme.chipBorder, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(!store.loading.isEmpty || !AppConfiguration.isConfigured)
                .opacity((!store.loading.isEmpty || !AppConfiguration.isConfigured) ? 0.45 : 1)
                .accessibilityLabel("更新直播")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.headerFill)

            Rectangle()
                .fill(theme.headerBorder)
                .frame(height: 1)
        }
    }

    /// 對應 012.tw/tool-tv 右側／下方的液態玻璃頻道列表卡片（.tvx-side）
    private func stationListPanel(split: Bool) -> some View {
        VStack(spacing: 9) {
            if let message = store.catalogError {
                MessageCard(symbol: "exclamationmark.triangle", title: String(localized: "無法載入頻道"), message: message)
            }
            if !AppConfiguration.isConfigured {
                setupBanner
            }

            LiveSummaryBanner(
                totalCount: store.channels.count,
                liveCount: store.liveChannels.count,
                listedCount: scopedChannels.count,
                lastUpdated: store.latestUpdatedAt
            )

            filterBar

            if historyEnabled && !store.recentChannels.isEmpty && scope == .all {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        Text("最近觀看")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.mutedText)
                        ForEach(Array(store.recentChannels.prefix(5))) { recent in
                            Button {
                                store.activeChannel = recent
                            } label: {
                                HStack(spacing: 5) {
                                    ChannelAvatar(channel: recent, url: store.thumbnailURL(for: recent), size: 18)
                                    Text(recent.name)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(theme.primaryText)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 9)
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

                        if channel.id != scopedChannels.last?.id {
                            Rectangle()
                                .fill(theme.rowDivider)
                                .frame(height: 1)
                        }
                    }

                    if scopedChannels.isEmpty {
                        ContentUnavailableView(
                            store.liveOnly ? "目前無直播中的頻道" : "此分類暫無頻道",
                            systemImage: store.liveOnly ? "dot.radiowaves.left.and.right" : "tv",
                            description: Text(store.liveOnly ? "可關閉「僅看直播」顯示全部電視台。" : "可點擊右上角「+」加入 YouTube 頻道。")
                        )
                        .padding(.vertical, 28)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(theme.listBorder, lineWidth: 1)
            }
            .refreshable {
                await store.refresh(Array(scopedChannels.prefix(4)), force: true)
            }
        }
        .padding(12)
        .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)
        .frame(maxHeight: split ? .infinity : nil)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                scopeChip(.all)
                scopeChip(.favorites)
                ForEach(ChannelCategory.allCases) { cat in
                    scopeChip(.category(cat))
                }

                Rectangle()
                    .fill(theme.rowDivider)
                    .frame(width: 1, height: 16)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.liveOnly.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(theme.liveDotColor)
                            .frame(width: 6, height: 6)
                        Text("僅看直播")
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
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
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                        Text(store.sortOrder.localizedTitle)
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .foregroundStyle(theme.mutedText)
                    .background(theme.chipBg, in: Capsule())
                    .overlay {
                        Capsule().stroke(theme.chipBorder, lineWidth: 1)
                    }
                }
            }
            .padding(.vertical, 1)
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
                .foregroundStyle(selected ? theme.actionText : theme.mutedText)
                .background(selected ? theme.actionBg : theme.chipBg, in: Capsule())
                .overlay {
                    Capsule()
                        .stroke(selected ? theme.actionBorder : theme.chipBorder, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var setupBanner: some View {
        Button { store.selectedTab = .settings } label: {
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(theme.accent)
                Text("服務尚未設定，完成 YouTube API 設定後即可收看")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2)
            }
            .foregroundStyle(theme.mutedText)
            .padding(10)
            .background(theme.chipBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(theme.chipBorder, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

/// 012.tw/tool-tv 風格電視台列表列（對應 .tvx-ch）：
/// 左側青色選中條、方塊漸層／台標、頻道名稱 +「分類 · YouTube  ● 直播中」柔和珊瑚紅狀態點，無 YouTube 縮略圖卡片。
private struct LiveStationRow: View {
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
        HStack(spacing: 10) {
            Button(action: onSelect) {
                HStack(spacing: 10) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 30)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? theme.accent : theme.primaryText)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(channel.category.localizedTitle)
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
                    .font(.footnote)
                    .foregroundStyle(store.isFavorite(channel) ? theme.accent : theme.mutedText.opacity(0.75))
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.isFavorite(channel) ? "取消收藏 \(channel.name)" : "收藏 \(channel.name)")
        }
        .padding(.horizontal, 11)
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
