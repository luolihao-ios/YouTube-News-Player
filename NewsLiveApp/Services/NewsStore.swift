import Foundation
import SwiftUI
import NewsCore

enum AppTab: Hashable { case home, channels, favorites, settings }

enum AuthState: Equatable {
    case checking
    case signedOut
    case signedIn
}

enum ChannelSortOrder: String, CaseIterable, Identifiable {
    case liveFirst = "直播優先"
    case viewers = "觀看人數"
    case name = "頻道名稱"

    var id: String { rawValue }
    var localizedTitle: String { String(localized: String.LocalizationValue(rawValue)) }
}

private enum CustomChannelError: LocalizedError {
    case invalidInput
    case duplicateChannel

    var errorDescription: String? {
        switch self {
        case .invalidInput:
            return String(localized: "請輸入有效的 YouTube @handle、頻道網址或頻道 ID。")
        case .duplicateChannel:
            return String(localized: "此頻道已在列表中。")
        }
    }
}

struct CachedIdentity: Codable {
    let channel: ResolvedChannel
    let resolvedAt: Date

    func isValid(at now: Date) -> Bool {
        let age = now.timeIntervalSince(resolvedAt)
        return age >= 0 && age < 86400
    }
}

@MainActor
final class NewsStore: ObservableObject {
    @Published var authState: AuthState = .checking
    @Published var selectedTab = AppTab.home
    @Published var selectedCategory: ChannelCategory?
    @Published var search = ""
    @Published var activeChannel: ChannelSeed?
    @Published var liveOnly = false
    @Published var sortOrder: ChannelSortOrder = .liveFirst
    @Published private(set) var snapshots: [String: ChannelSnapshot] = [:]
    @Published private(set) var channelIdentities: [String: CachedIdentity] = [:]
    @Published private(set) var loading = Set<String>()
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var library: LibraryState
    @Published private(set) var catalogError: String?
    @Published private(set) var clock = Date()
    @Published private(set) var sleepTimerEnd: Date?
    @Published var toastMessage: String?

    private var curatedChannels: [ChannelSeed] = []
    private let defaults: UserDefaults
    private let cacheURL: URL
    private let identitiesURL: URL
    private var cacheGeneration = 0
    private var sleepTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var client: YouTubeClient { YouTubeClient(apiKey: AppConfiguration.apiKey, bundleID: AppConfiguration.bundleID) }
    private var feedClient: FeedClient? {
        AppConfiguration.feedBaseURL.map { FeedClient(baseURL: $0, bundleID: AppConfiguration.bundleID) }
    }
    private var lastSharedFeedFetchAt: Date?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        library = LibraryState.restore(from: defaults.data(forKey: "library.v1"))
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        cacheURL = root.appendingPathComponent("youtube-metadata-v1.json")
        identitiesURL = root.appendingPathComponent("youtube-identities-v1.json")

        if let url = Bundle.main.url(forResource: "channels", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let seeds = try? JSONDecoder().decode([ChannelSeed].self, from: data) {
            curatedChannels = seeds
        } else {
            catalogError = String(localized: "頻道清單無法讀取，請重新安裝或聯絡開發者。")
        }

        let now = Date()
        if let data = try? Data(contentsOf: cacheURL),
           let saved = try? JSONDecoder().decode([String: ChannelSnapshot].self, from: data) {
            snapshots = saved.filter { !$0.value.isExpired(at: now) }
            persistCache()
        }
        if let data = try? Data(contentsOf: identitiesURL),
           let saved = try? JSONDecoder().decode([String: CachedIdentity].self, from: data) {
            channelIdentities = saved.filter { $0.value.isValid(at: now) }
            persistIdentities()
        }
    }

    var channels: [ChannelSeed] { curatedChannels + library.customChannels }
    var filteredChannels: [ChannelSeed] { ChannelFilter.apply(channels, query: search, category: selectedCategory) }
    var favoriteChannels: [ChannelSeed] { library.favorites.compactMap { id in channels.first { $0.id == id } } }
    var recentChannels: [ChannelSeed] { library.recent.compactMap { id in channels.first { $0.id == id } } }
    var liveChannels: [ChannelSeed] { channels.filter { isLive($0) } }
    var recommendations: [ChannelSeed] { channels.filter { !isFavorite($0) } }

    var latestUpdatedAt: Date? {
        snapshots.values.map(\.checkedAt).max()
    }

    func isLive(_ channel: ChannelSeed) -> Bool {
        snapshots[channel.id]?.isFresh == true && !(snapshots[channel.id]?.videos.isEmpty ?? true)
    }

    func thumbnailURL(for channel: ChannelSeed) -> URL? {
        snapshots[channel.id]?.channel.thumbnailURL ?? channelIdentities[channel.id]?.channel.thumbnailURL
    }

    func isCustomChannel(_ channel: ChannelSeed) -> Bool {
        library.customChannels.contains { $0.id == channel.id }
    }

    func isFavorite(_ channel: ChannelSeed) -> Bool { library.favorites.contains(channel.id) }

    func toggleFavorite(_ channel: ChannelSeed) {
        let next = !isFavorite(channel)
        library.setFavorite(channel.id, enabled: next)
        persistLibrary()
        showToast(next ? String(localized: "已加入收藏") : String(localized: "已取消收藏"))
    }

    func removeFavorites(at indices: IndexSet) {
        let ids = indices.compactMap { favoriteChannels.indices.contains($0) ? favoriteChannels[$0].id : nil }
        for id in ids { library.setFavorite(id, enabled: false) }
        persistLibrary()
    }

    func moveFavorites(from indices: IndexSet, to destination: Int) {
        library.moveFavorites(from: indices, to: destination)
        persistLibrary()
    }

    func clearAllFavorites() {
        library.clearFavorites()
        persistLibrary()
    }

    func addCustomChannel(input: String, category: ChannelCategory) async throws -> ChannelSeed {
        let parsed = ChannelSeed.parseChannelInput(input)
        guard parsed.handle != nil || parsed.channelID != nil else {
            throw CustomChannelError.invalidInput
        }
        let resolved: ResolvedChannel
        if let feedClient {
            do {
                resolved = try await feedClient.resolve(handle: parsed.handle ?? "", channelID: parsed.channelID)
            } catch {
                guard AppConfiguration.hasDirectAPIKey else { throw error }
                resolved = try await client.resolve(handle: parsed.handle ?? "", channelID: parsed.channelID)
            }
        } else {
            resolved = try await client.resolve(handle: parsed.handle ?? "", channelID: parsed.channelID)
        }
        let seedID = parsed.handle ?? resolved.id
        let duplicate = channels.contains {
            $0.youtubeChannelID == resolved.id || $0.id.caseInsensitiveCompare(seedID) == .orderedSame
        }
        guard !duplicate else { throw CustomChannelError.duplicateChannel }

        let monogram = String(resolved.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2)).uppercased()
        let seed = ChannelSeed(
            id: seedID,
            name: resolved.title,
            subtitle: String(localized: "自訂頻道・YouTube"),
            category: category,
            monogram: monogram.isEmpty ? "TV" : monogram,
            color: "0EA5E9",
            youtubeChannelID: resolved.id
        )
        library.addCustomChannel(seed)
        channelIdentities[seed.id] = CachedIdentity(channel: resolved, resolvedAt: Date())
        persistLibrary()
        persistIdentities()
        showToast(String(localized: "已加入 \(seed.name)"))
        Task { await refresh(seed, force: true) }
        return seed
    }

    func removeCustomChannel(_ channel: ChannelSeed) {
        guard isCustomChannel(channel) else { return }
        if activeChannel?.id == channel.id { activeChannel = nil }
        library.removeCustomChannel(id: channel.id)
        snapshots.removeValue(forKey: channel.id)
        channelIdentities.removeValue(forKey: channel.id)
        persistLibrary()
        persistCache()
        persistIdentities()
        showToast(String(localized: "已移除自訂頻道"))
    }

    func didStartPlaying(_ channel: ChannelSeed) {
        library.recordViewing(channel.id, enabled: defaults.bool(forKey: "historyEnabled"))
        persistLibrary()
    }

    func clearHistory() {
        library.clearHistory()
        persistLibrary()
    }

    func clearCache() {
        cacheGeneration += 1
        lastSharedFeedFetchAt = nil
        snapshots = [:]
        channelIdentities = [:]
        errors = [:]
        loading = []
        try? FileManager.default.removeItem(at: cacheURL)
        try? FileManager.default.removeItem(at: identitiesURL)
    }

    func expireCache() {
        let now = Date()
        clock = now
        let valid = snapshots.filter { !$0.value.isExpired(at: now) }
        if valid.count != snapshots.count {
            snapshots = valid
            persistCache()
        }
        let validIdentities = channelIdentities.filter { $0.value.isValid(at: now) }
        if validIdentities.count != channelIdentities.count {
            channelIdentities = validIdentities
            persistIdentities()
        }
    }

    func checkAuthSession() async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--capture-tab") {
            authState = .signedIn
            return
        }
        #endif
        let present = await PlayerWebData.hasYouTubeSession()
        authState = present ? .signedIn : .signedOut
    }

    func markSignedIn() {
        authState = .signedIn
    }

    func markSignedOut() {
        PlayerSession.pauseCurrent()
        activeChannel = nil
        authState = .signedOut
    }

    /// 在目前主畫面直接載入並播放該頻道，不額外彈出播放器視窗。
    func open(_ channel: ChannelSeed) {
        activeChannel = channel
        selectedTab = .home
    }

    func browse(_ category: ChannelCategory? = nil) {
        selectedCategory = category
        search = ""
        selectedTab = .channels
    }

    func orderedChannels(_ list: [ChannelSeed], liveOnly: Bool? = nil, sort: ChannelSortOrder? = nil) -> [ChannelSeed] {
        let filterLive = liveOnly ?? self.liveOnly
        let activeSort = sort ?? self.sortOrder
        let base = filterLive ? list.filter { isLive($0) } : list
        switch activeSort {
        case .liveFirst:
            return base.enumerated().sorted { lhs, rhs in
                let lhsLive = isLive(lhs.element)
                let rhsLive = isLive(rhs.element)
                if lhsLive != rhsLive { return lhsLive }
                return lhs.offset < rhs.offset
            }.map(\.element)
        case .viewers:
            return base.enumerated().sorted { lhs, rhs in
                let lhsLive = isLive(lhs.element)
                let rhsLive = isLive(rhs.element)
                if lhsLive != rhsLive { return lhsLive }
                let lhsViewers = snapshots[lhs.element.id]?.videos.first?.concurrentViewers ?? 0
                let rhsViewers = snapshots[rhs.element.id]?.videos.first?.concurrentViewers ?? 0
                if lhsViewers != rhsViewers { return lhsViewers > rhsViewers }
                return lhs.offset < rhs.offset
            }.map(\.element)
        case .name:
            return base.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func selectAdjacentChannel(offset: Int, in list: [ChannelSeed]) {
        guard !list.isEmpty else { return }
        guard let current = activeChannel,
              let index = list.firstIndex(where: { $0.id == current.id }) else {
            activeChannel = list.first
            return
        }
        let nextIndex = (index + offset + list.count) % list.count
        activeChannel = list[nextIndex]
    }

    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        sleepTask = nil
        guard let minutes, minutes > 0 else {
            sleepTimerEnd = nil
            showToast(String(localized: "已關閉睡眠定時"))
            return
        }
        let target = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimerEnd = target
        showToast(String(localized: "將於 \(minutes) 分鐘後自動暫停播放"))
        sleepTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(minutes * 60)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            PlayerSession.pauseCurrent()
            self.sleepTimerEnd = nil
            self.sleepTask = nil
            self.showToast(String(localized: "已依睡眠定時暫停播放"))
        }
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        toastTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2.2)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                self.toastMessage = nil
            }
        }
    }

    func clearAllLocalData(resetAppearance: () -> Void) {
        clearAllFavorites()
        for custom in library.customChannels {
            library.removeCustomChannel(id: custom.id)
        }
        library.clearHistory()
        persistLibrary()
        clearCache()
        PlaybackDiagnostics.shared.clear()
        setSleepTimer(minutes: nil)
        activeChannel = nil
        resetAppearance()
    }

    func bootstrap() async {
        expireCache()
        guard AppConfiguration.isConfigured else { return }
        if await refreshFromSharedFeed() {
            return
        }
        guard AppConfiguration.hasDirectAPIKey else { return }
        await resolveAllIdentities()
        let initialTargets = favoriteChannels.isEmpty ? Array(channels.prefix(4)) : Array(favoriteChannels.prefix(4))
        await refresh(initialTargets)
    }

    /// 優先從 Cloudflare Worker 一次拉取全部精選頻道的台標與直播狀態；未設定或失敗時可無縫退回直連模式。
    @discardableResult
    private func refreshFromSharedFeed(force: Bool = false) async -> Bool {
        guard let feedClient else { return false }
        let now = Date()
        if !force, let last = lastSharedFeedFetchAt, now.timeIntervalSince(last) < 60,
           curatedChannels.allSatisfy({ snapshots[$0.id]?.isFresh == true }) {
            return true
        }
        let generation = cacheGeneration
        do {
            let feed = try await feedClient.fetchFeed()
            guard generation == cacheGeneration else { return true }
            lastSharedFeedFetchAt = Date()
            for (seedID, snapshot) in feed.snapshots {
                snapshots[seedID] = snapshot
                channelIdentities[seedID] = CachedIdentity(channel: snapshot.channel, resolvedAt: snapshot.channelResolvedAt)
                errors[seedID] = nil
            }
            persistCache()
            persistIdentities()
            return true
        } catch {
            return false
        }
    }

    /// 批次查詢全部頻道台標（每 50 個頻道僅耗 1 API unit），消除未查詢頻道的視覺割裂感。
    func resolveAllIdentities() async {
        guard AppConfiguration.hasDirectAPIKey else { return }
        let now = Date()
        let missing = channels.filter { channel in
            guard let ytID = channel.youtubeChannelID, !ytID.isEmpty else { return false }
            if let snapshot = snapshots[channel.id], snapshot.canReuseChannel(at: now) { return false }
            if let cached = channelIdentities[channel.id], cached.isValid(at: now) { return false }
            return true
        }
        let ids = missing.compactMap(\.youtubeChannelID)
        guard !ids.isEmpty else { return }
        do {
            let resolvedMap = try await client.resolveBatch(channelIDs: ids)
            for channel in missing {
                if let ytID = channel.youtubeChannelID, let resolved = resolvedMap[ytID] {
                    channelIdentities[channel.id] = CachedIdentity(channel: resolved, resolvedAt: now)
                }
            }
            persistIdentities()
        } catch {
            // 台標預載失敗不影響主要直播查詢。
        }
    }

    func refreshCategoryIfNeeded(_ category: ChannelCategory?) async {
        guard AppConfiguration.isConfigured else { return }
        if feedClient != nil, await refreshFromSharedFeed() {
            let customTargets = ChannelFilter.apply(library.customChannels, query: "", category: category)
                .filter { snapshots[$0.id]?.isFresh != true && !loading.contains($0.id) }
            if !customTargets.isEmpty { await refresh(customTargets) }
            return
        }
        guard AppConfiguration.hasDirectAPIKey else { return }
        let targets = ChannelFilter.apply(channels, query: "", category: category)
            .filter { snapshots[$0.id]?.isFresh != true && !loading.contains($0.id) }
            .prefix(3)
        await refresh(Array(targets))
    }

    func refresh(_ items: [ChannelSeed], force: Bool = false) async {
        if await refreshFromSharedFeed(force: force) {
            let remaining = items.filter { isCustomChannel($0) || snapshots[$0.id]?.isFresh != true }
            guard !remaining.isEmpty else { return }
            for channel in remaining {
                guard !Task.isCancelled else { return }
                await refresh(channel, force: force)
                if errors[channel.id] == YouTubeError.quotaExceeded.localizedDescription { return }
            }
            return
        }
        // 不在背景輪詢。依序查詢，避免首頁同時發送大量 search.list。
        for channel in items {
            guard !Task.isCancelled else { return }
            await refresh(channel, force: force)
            if errors[channel.id] == YouTubeError.quotaExceeded.localizedDescription { return }
        }
    }

    func refresh(_ channel: ChannelSeed, force: Bool = false) async {
        expireCache()
        guard !loading.contains(channel.id) else { return }
        if !force, snapshots[channel.id]?.isFresh == true { return }
        if !isCustomChannel(channel), await refreshFromSharedFeed(force: force), snapshots[channel.id]?.isFresh == true {
            return
        }
        let generation = cacheGeneration
        let api = client
        let sharedFeed = feedClient
        loading.insert(channel.id)
        errors[channel.id] = nil
        defer { if generation == cacheGeneration { loading.remove(channel.id) } }
        do {
            let now = Date()
            let resolved: ResolvedChannel
            let resolvedAt: Date
            if let existing = snapshots[channel.id], existing.canReuseChannel(at: now) {
                resolved = existing.channel
                resolvedAt = existing.channelResolvedAt
            } else if let identity = channelIdentities[channel.id], identity.isValid(at: now) {
                resolved = identity.channel
                resolvedAt = identity.resolvedAt
            } else if let sharedFeed, !AppConfiguration.hasDirectAPIKey {
                resolved = try await sharedFeed.resolve(handle: channel.id, channelID: channel.youtubeChannelID)
                resolvedAt = now
                channelIdentities[channel.id] = CachedIdentity(channel: resolved, resolvedAt: resolvedAt)
                persistIdentities()
            } else {
                resolved = try await api.resolve(handle: channel.id, channelID: channel.youtubeChannelID)
                resolvedAt = now
                channelIdentities[channel.id] = CachedIdentity(channel: resolved, resolvedAt: resolvedAt)
                persistIdentities()
            }
            guard generation == cacheGeneration else { return }
            let videos: [LiveVideo]
            if let sharedFeed, !AppConfiguration.hasDirectAPIKey {
                videos = try await sharedFeed.liveVideos(channelID: resolved.id)
            } else if let sharedFeed {
                if let fetched = try? await sharedFeed.liveVideos(channelID: resolved.id) {
                    videos = fetched
                } else {
                    videos = try await api.liveVideos(channelID: resolved.id)
                }
            } else {
                videos = try await api.liveVideos(channelID: resolved.id)
            }
            try Task.checkCancellation()
            guard generation == cacheGeneration else { return }
            snapshots[channel.id] = ChannelSnapshot(channel: resolved, videos: videos, checkedAt: Date(), channelResolvedAt: resolvedAt)
            persistCache()
        } catch is CancellationError {
            return
        } catch {
            if generation == cacheGeneration { errors[channel.id] = error.localizedDescription }
        }
    }

    func statusText(_ channel: ChannelSeed) -> String {
        if loading.contains(channel.id) { return String(localized: "正在查詢 YouTube…") }
        if errors[channel.id] != nil { return String(localized: "查詢失敗・點擊重試") }
        guard let snapshot = snapshots[channel.id] else { return String(localized: "點擊查看直播") }
        if !snapshot.isFresh { return String(localized: "上次資料・點擊更新") }
        guard let video = snapshot.videos.first else { return String(localized: "暫無可嵌入的公開直播") }
        return video.viewerText ?? String(localized: "直播中")
    }

    private func persistLibrary() {
        if let data = try? JSONEncoder().encode(library) { defaults.set(data, forKey: "library.v1") }
    }

    private func persistCache() {
        snapshots = snapshots.filter { !$0.value.isExpired(at: Date()) }
        if let data = try? JSONEncoder().encode(snapshots) { try? data.write(to: cacheURL, options: .atomic) }
    }

    private func persistIdentities() {
        let now = Date()
        channelIdentities = channelIdentities.filter { $0.value.isValid(at: now) }
        if let data = try? JSONEncoder().encode(channelIdentities) { try? data.write(to: identitiesURL, options: .atomic) }
    }
}
