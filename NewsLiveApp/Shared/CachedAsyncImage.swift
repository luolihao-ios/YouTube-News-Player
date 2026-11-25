import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

private enum ImagePipeline {
    static let cache: URLCache = {
        URLCache(memoryCapacity: 20 * 1024 * 1024, diskCapacity: 100 * 1024 * 1024, diskPath: "NewsLiveImageCache")
    }()

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = cache
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }()

    static func decode(_ data: Data) -> Image? {
        #if os(macOS)
        guard let nsImage = NSImage(data: data) else { return nil }
        return Image(nsImage: nsImage)
        #else
        guard let uiImage = UIImage(data: data) else { return nil }
        return Image(uiImage: uiImage)
        #endif
    }
}

/// 附帶記憶體與磁碟快取的非同步圖片元件，避免列表捲動或切換分頁時重複閃爍。
struct CachedAsyncImage<Placeholder: View>: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var loadedImage: Image?

    var body: some View {
        Group {
            if let loadedImage {
                loadedImage
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            loadedImage = nil
            guard let url else { return }
            let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
            if let cached = ImagePipeline.cache.cachedResponse(for: request),
               let decoded = ImagePipeline.decode(cached.data) {
                loadedImage = decoded
                return
            }
            do {
                let (data, response) = try await ImagePipeline.session.data(for: request)
                guard !Task.isCancelled else { return }
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let decoded = ImagePipeline.decode(data) {
                    loadedImage = decoded
                }
            } catch {
                // 圖片失敗時保留佔位圖，不中斷介面顯示。
            }
        }
    }
}
