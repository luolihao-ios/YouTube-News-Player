import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ChannelCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case taiwan = "台灣新聞", international = "國際新聞", finance = "財經", general = "綜合"
    public var id: String { rawValue }
    public var symbol: String {
        switch self {
        case .taiwan: return "building.2.crop.circle"
        case .international: return "globe.asia.australia"
        case .finance: return "chart.line.uptrend.xyaxis"
        case .general: return "newspaper"
        }
    }
}

public struct ChannelSeed: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let category: ChannelCategory
    public let monogram: String
    public let color: String
    public let youtubeChannelID: String?
    public init(id: String, name: String, subtitle: String, category: ChannelCategory, monogram: String, color: String, youtubeChannelID: String? = nil) {
        self.id = id; self.name = name; self.subtitle = subtitle
        self.category = category; self.monogram = monogram; self.color = color
        self.youtubeChannelID = youtubeChannelID
    }
    public var channelURL: URL {
        if let youtubeChannelID { return URL(string: "https://www.youtube.com/channel/\(youtubeChannelID)")! }
        return URL(string: "https://www.youtube.com/@\(id)")!
    }

    /// 解析使用者輸入的 YouTube 頻道網址、@handle 或 Channel ID。
    public static func parseChannelInput(_ raw: String) -> (handle: String?, channelID: String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, nil) }

        if trimmed.range(of: #"^UC[A-Za-z0-9_-]{22}$"#, options: .regularExpression) != nil {
            return (nil, trimmed)
        }

        if let url = URL(string: trimmed), let host = url.host?.lowercased(),
           ["youtube.com", "www.youtube.com", "m.youtube.com"].contains(host) {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 2, parts[0].lowercased() == "channel",
               parts[1].range(of: #"^UC[A-Za-z0-9_-]{22}$"#, options: .regularExpression) != nil {
                return (nil, parts[1])
            }
            if let first = parts.first, first.hasPrefix("@") {
                let handle = String(first.dropFirst())
                if handle.range(of: #"^[A-Za-z0-9_.-]{2,60}$"#, options: .regularExpression) != nil {
                    return (handle, nil)
                }
            }
            if parts.count >= 2, ["c", "user"].contains(parts[0].lowercased()) {
                let handle = parts[1]
                if handle.range(of: #"^[A-Za-z0-9_.-]{2,60}$"#, options: .regularExpression) != nil {
                    return (handle, nil)
                }
            }
            return (nil, nil)
        }

        let candidate = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        if candidate.range(of: #"^[A-Za-z0-9_.-]{2,60}$"#, options: .regularExpression) != nil {
            return (candidate, nil)
        }
        return (nil, nil)
    }
}

public struct ResolvedChannel: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let thumbnailURL: URL?
    public init(id: String, title: String, thumbnailURL: URL?) {
        self.id = id; self.title = title; self.thumbnailURL = thumbnailURL
    }
}

public struct ChannelSnapshot: Codable, Sendable {
    public let channel: ResolvedChannel
    public let videos: [LiveVideo]
    public let checkedAt: Date
    public let channelResolvedAt: Date
    public init(channel: ResolvedChannel, videos: [LiveVideo], checkedAt: Date, channelResolvedAt: Date) {
        self.channel = channel; self.videos = videos; self.checkedAt = checkedAt; self.channelResolvedAt = channelResolvedAt
    }
    public var isFresh: Bool { isFresh(at: Date()) }
    public func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(checkedAt)
        return age >= 0 && age < 900
    }
    public func canReuseChannel(at now: Date) -> Bool {
        let age = now.timeIntervalSince(channelResolvedAt)
        return age >= 0 && age < 86400
    }
    public func isExpired(at now: Date) -> Bool {
        let age = now.timeIntervalSince(checkedAt)
        return age < 0 || age >= 86400 || !canReuseChannel(at: now)
    }
}

public struct LiveVideo: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let channelID: String
    public let title: String
    public let description: String
    public let thumbnailURL: URL?
    public let concurrentViewers: UInt?
    public let fetchedAt: Date
    public var watchURL: URL { URL(string: "https://www.youtube.com/watch?v=\(id)")! }
    public var viewerText: String? {
        concurrentViewers.map { "\($0.formatted()) 人正在觀看" }
    }
}

public enum ChannelFilter {
    public static func preferred(_ channels: [ChannelSeed], liveIDs: Set<String>, category: ChannelCategory?) -> [ChannelSeed] {
        let visible = apply(channels, query: "", category: category)
        let live = visible.filter { liveIDs.contains($0.id) }
        return live.isEmpty ? visible : live
    }
    public static func apply(_ channels: [ChannelSeed], query: String, category: ChannelCategory?) -> [ChannelSeed] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return channels.filter {
            (category == nil || $0.category == category) &&
            (text.isEmpty || "\($0.name) \($0.id) \($0.subtitle)".localizedStandardContains(text))
        }
    }
}

public struct LibraryState: Codable, Equatable, Sendable {
    public private(set) var favorites: [String] = []
    public private(set) var recent: [String] = []
    public private(set) var customChannels: [ChannelSeed] = []
    public init() {}

    enum CodingKeys: String, CodingKey {
        case favorites, recent, customChannels
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        favorites = try container.decodeIfPresent([String].self, forKey: .favorites) ?? []
        recent = try container.decodeIfPresent([String].self, forKey: .recent) ?? []
        customChannels = try container.decodeIfPresent([ChannelSeed].self, forKey: .customChannels) ?? []
    }

    public static func restore(from data: Data?) -> Self {
        guard let data, var state = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        state.favorites = unique(state.favorites)
        state.recent = Array(unique(state.recent).prefix(20))
        var seenIDs = Set<String>()
        var seenYouTubeIDs = Set<String>()
        state.customChannels = state.customChannels.filter { channel in
            let idOK = seenIDs.insert(channel.id.lowercased()).inserted
            let ytOK = channel.youtubeChannelID.map { seenYouTubeIDs.insert($0).inserted } ?? true
            return idOK && ytOK
        }
        return state
    }

    public mutating func setFavorite(_ id: String, enabled: Bool) {
        favorites.removeAll { $0 == id }
        if enabled { favorites.append(id) }
    }
    public mutating func clearFavorites() {
        favorites = []
    }
    public mutating func addCustomChannel(_ channel: ChannelSeed) {
        customChannels.removeAll {
            $0.id.caseInsensitiveCompare(channel.id) == .orderedSame
                || ($0.youtubeChannelID != nil && $0.youtubeChannelID == channel.youtubeChannelID)
        }
        customChannels.append(channel)
    }
    public mutating func removeCustomChannel(id: String) {
        customChannels.removeAll { $0.id == id }
        favorites.removeAll { $0 == id }
        recent.removeAll { $0 == id }
    }
    public mutating func moveFavorites(from indices: IndexSet, to destination: Int) {
        let moving = indices.sorted().compactMap { favorites.indices.contains($0) ? favorites[$0] : nil }
        let valid = indices.filter { favorites.indices.contains($0) }
        for index in valid.sorted(by: >) { favorites.remove(at: index) }
        let insertion = max(0, min(favorites.count, destination - valid.filter { $0 < destination }.count))
        favorites.insert(contentsOf: moving, at: insertion)
    }
    public mutating func recordViewing(_ id: String, enabled: Bool) {
        guard enabled else { return }
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        recent = Array(recent.prefix(20))
    }
    public mutating func clearHistory() { recent = [] }
    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}

public struct PlayerConfiguration: Sendable {
    public let videoID: String
    public let origin: URL
    public init(videoID: String, bundleID: String) throws {
        guard videoID.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil,
              bundleID.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil,
              let origin = URL(string: "https://\(bundleID.lowercased())") else {
            throw YouTubeError.invalidPlayerConfiguration
        }
        self.videoID = videoID; self.origin = origin
    }
    public var json: String {
        let data = try! JSONSerialization.data(withJSONObject: ["videoID": videoID, "origin": origin.absoluteString], options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
    public var pageRequest: URLRequest {
        var request = URLRequest(url: origin.appendingPathComponent("player"))
        request.setValue(origin.absoluteString, forHTTPHeaderField: "Referer")
        return request
    }
    public var embedRequest: URLRequest {
        let url = URL(string: "https://www.youtube.com/embed/\(videoID)?playsinline=1&autoplay=1")!
        var request = URLRequest(url: url)
        request.setValue(origin.absoluteString, forHTTPHeaderField: "Referer")
        return request
    }
}

public enum AppVersion {
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        func components(_ text: String) -> [Int]? {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false)
            guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
            let numbers = parts.compactMap { Int($0) }
            return numbers.count == parts.count ? numbers : nil
        }
        guard let lhs = components(remote), let rhs = components(local) else { return false }
        for index in 0..<max(lhs.count, rhs.count) {
            let a = index < lhs.count ? lhs[index] : 0
            let b = index < rhs.count ? rhs[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}
