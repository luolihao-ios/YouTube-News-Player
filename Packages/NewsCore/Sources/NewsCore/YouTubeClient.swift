import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum YouTubeError: LocalizedError, Equatable, Sendable {
    case missingAPIKey, quotaExceeded, accessDenied, channelNotFound, invalidResponse, invalidPlayerConfiguration
    case server(Int)
    public var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "尚未設定 YouTube API。請由開發者完成服務設定。"
        case .quotaExceeded: return "YouTube API 配額暫時用完，請稍後重試，或前往 YouTube 觀看。"
        case .accessDenied: return "YouTube API 授權失敗，請檢查 API Key、服務啟用和 App 限制設定。"
        case .channelNotFound: return "找不到這個 YouTube 頻道。"
        case .invalidResponse: return "YouTube 回傳的資料無法讀取，請稍後重試。"
        case .invalidPlayerConfiguration: return "播放器設定無效。"
        case .server(let code): return "YouTube 服務暫時無法使用（\(code)）。"
        }
    }
}

public struct YouTubeClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let apiKey: String
    private let bundleID: String
    private let transport: Transport

    public init(apiKey: String, bundleID: String, transport: @escaping Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw YouTubeError.invalidResponse }
        return (data, http)
    }) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bundleID = bundleID
        self.transport = transport
    }

    public func resolve(handle: String, channelID: String? = nil) async throws -> ResolvedChannel {
        // 目录使用稳定 Channel ID；保留 handle 入口兼容未固定身份的新频道。
        let identity = channelID.map { ["id": $0] } ?? ["forHandle": handle]
        let envelope: ChannelEnvelope = try await get("channels", parameters: identity.merging(["part": "snippet"]) { _, new in new })
        guard let item = envelope.items.first, channelID == nil || item.id == channelID else { throw YouTubeError.channelNotFound }
        return ResolvedChannel(id: item.id, title: item.snippet.title, thumbnailURL: item.snippet.thumbnails?.best)
    }

    /// 批次查詢多個 Channel ID 的台標與官方名稱（每次最多 50 個，僅耗 1 unit）。
    public func resolveBatch(channelIDs: [String]) async throws -> [String: ResolvedChannel] {
        var seen = Set<String>()
        let uniqueIDs = channelIDs
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !uniqueIDs.isEmpty else { return [:] }
        var resolved: [String: ResolvedChannel] = [:]
        var index = 0
        while index < uniqueIDs.count {
            let end = min(index + 50, uniqueIDs.count)
            let batch = Array(uniqueIDs[index..<end])
            let envelope: ChannelEnvelope = try await get("channels", parameters: [
                "id": batch.joined(separator: ","),
                "part": "snippet"
            ])
            for item in envelope.items {
                resolved[item.id] = ResolvedChannel(id: item.id, title: item.snippet.title, thumbnailURL: item.snippet.thumbnails?.best)
            }
            index = end
        }
        return resolved
    }

    public func liveVideos(channelID: String) async throws -> [LiveVideo] {
        let search: SearchEnvelope = try await get("search", parameters: [
            "part": "snippet", "channelId": channelID, "type": "video", "eventType": "live",
            "videoEmbeddable": "true", "videoSyndicated": "true", "maxResults": "5"
        ])
        let ids = search.items.compactMap(\.id.videoId)
        guard !ids.isEmpty else { return [] }
        let videos: VideoEnvelope = try await get("videos", parameters: [
            "part": "snippet,status,liveStreamingDetails", "id": ids.joined(separator: ",")
        ])
        return videos.items.compactMap { video in
            guard video.status.embeddable == true,
                  video.status.privacyStatus == "public",
                  video.snippet.channelId == channelID,
                  video.snippet.liveBroadcastContent == "live",
                  video.liveStreamingDetails?.actualEndTime == nil,
                  video.id.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil else { return nil }
            return LiveVideo(id: video.id, channelID: channelID, title: video.snippet.title,
                             description: video.snippet.description ?? "", thumbnailURL: video.snippet.thumbnails?.best,
                             concurrentViewers: video.liveStreamingDetails?.concurrentViewers.flatMap(UInt.init), fetchedAt: Date())
        }.sorted { ($0.concurrentViewers ?? 0) > ($1.concurrentViewers ?? 0) }
    }

    private func get<T: Decodable>(_ path: String, parameters: [String: String]) async throws -> T {
        guard !apiKey.isEmpty, !apiKey.contains("$("), apiKey != "YOUR_YOUTUBE_API_KEY" else { throw YouTubeError.missingAPIKey }
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/\(path)")!
        components.queryItems = (parameters.merging(["key": apiKey]) { _, new in new })
            .sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        let (data, response) = try await transport(request)
        guard (200..<300).contains(response.statusCode) else {
            let reason = (try? JSONDecoder().decode(ErrorEnvelope.self, from: data))?.error.errors?.first?.reason
            if reason == "quotaExceeded" || reason == "dailyLimitExceeded" || response.statusCode == 429 { throw YouTubeError.quotaExceeded }
            if response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403 { throw YouTubeError.accessDenied }
            throw YouTubeError.server(response.statusCode)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw YouTubeError.invalidResponse }
    }
}

public struct SharedFeedResponse: Codable, Sendable {
    public let generatedAt: Date
    public let snapshots: [String: ChannelSnapshot]
    public init(generatedAt: Date, snapshots: [String: ChannelSnapshot]) {
        self.generatedAt = generatedAt
        self.snapshots = snapshots
    }
}

/// 透過 Cloudflare Worker 取得共用的直播快取資料，避免客戶端直接暴露 API Key 並節省配額。
public struct FeedClient: Sendable {
    private let baseURL: URL
    private let bundleID: String
    private let transport: YouTubeClient.Transport

    public init(baseURL: URL, bundleID: String, transport: @escaping YouTubeClient.Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw YouTubeError.invalidResponse }
        return (data, http)
    }) {
        self.baseURL = baseURL
        self.bundleID = bundleID
        self.transport = transport
    }

    public func fetchFeed() async throws -> SharedFeedResponse {
        try await get(path: "v1/feed")
    }

    public func resolve(handle: String, channelID: String? = nil) async throws -> ResolvedChannel {
        var queryItems: [URLQueryItem] = []
        if let channelID, !channelID.isEmpty {
            queryItems.append(URLQueryItem(name: "channelId", value: channelID))
        } else {
            queryItems.append(URLQueryItem(name: "handle", value: handle))
        }
        return try await get(path: "v1/resolve", queryItems: queryItems)
    }

    public func liveVideos(channelID: String) async throws -> [LiveVideo] {
        struct LiveEnvelope: Decodable { let videos: [LiveVideo] }
        let envelope: LiveEnvelope = try await get(path: "v1/channel/\(channelID)/live")
        return envelope.videos
    }

    private func get<T: Decodable>(path: String, queryItems: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw YouTubeError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        let (data, response) = try await transport(request)
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 429 { throw YouTubeError.quotaExceeded }
            if response.statusCode == 404 { throw YouTubeError.channelNotFound }
            if response.statusCode == 401 || response.statusCode == 403 { throw YouTubeError.accessDenied }
            throw YouTubeError.server(response.statusCode)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: false)) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO8601 date: \(text)")
        }
        do { return try decoder.decode(T.self, from: data) }
        catch { throw YouTubeError.invalidResponse }
    }
}

private struct Thumbnails: Decodable {
    struct Image: Decodable { let url: URL }
    let `default`: Image?
    let medium: Image?
    let high: Image?
    let maxres: Image?
    var best: URL? { maxres?.url ?? high?.url ?? medium?.url ?? `default`?.url }
}
private struct Snippet: Decodable {
    let title: String
    let channelId: String?
    let description: String?
    let liveBroadcastContent: String?
    let thumbnails: Thumbnails?
}
private struct ChannelEnvelope: Decodable {
    struct Item: Decodable { let id: String; let snippet: Snippet }
    let items: [Item]
}
private struct SearchEnvelope: Decodable {
    struct Item: Decodable {
        struct ID: Decodable { let videoId: String? }
        let id: ID
    }
    let items: [Item]
}
private struct VideoEnvelope: Decodable {
    struct Item: Decodable {
        struct Status: Decodable { let embeddable: Bool?; let privacyStatus: String? }
        struct Details: Decodable { let actualEndTime: String?; let concurrentViewers: String? }
        let id: String
        let snippet: Snippet
        let status: Status
        let liveStreamingDetails: Details?
    }
    let items: [Item]
}
private struct ErrorEnvelope: Decodable {
    struct ErrorBody: Decodable {
        struct Detail: Decodable { let reason: String }
        let errors: [Detail]?
    }
    let error: ErrorBody
}
