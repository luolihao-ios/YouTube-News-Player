import SwiftUI

@main
@MainActor
struct NewsLiveApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
    @StateObject private var store: NewsStore
    @AppStorage("appearance") private var appearance = "dark"

    init() {
        let initialStore = NewsStore()
        #if DEBUG
        // 僅用于采集真实页面；不填充收藏、不触发播放或同意播放器条款。
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--capture-tab"), arguments.indices.contains(index + 1) {
            switch arguments[index + 1] {
            case "home": initialStore.selectedTab = .home
            case "channels": initialStore.selectedTab = .channels
            case "favorites": initialStore.selectedTab = .favorites
            case "settings": initialStore.selectedTab = .settings
            default: break
            }
        }
        #endif
        _store = StateObject(wrappedValue: initialStore)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if os(iOS)
                RootView()
                #else
                DesktopRootView()
                    .frame(minWidth: 960, minHeight: 640)
                #endif
            }
            .environmentObject(store)
            .tint(.tvCyan)
            .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
            .task { await store.checkAuthSession() }
        }
        #if os(macOS) || os(visionOS)
        .defaultSize(width: 1240, height: 840)
        #endif
    }
}
