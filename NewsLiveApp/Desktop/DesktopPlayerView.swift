import SwiftUI
import NewsCore

/// macOS 與 visionOS 左側原位播放器面板：點選右側電視台後直接在此播放，不切換畫面或彈窗。
struct DesktopPlayerView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("playerConsent.v1") private var playerConsent = false

    @StateObject private var session = PlayerSession()
    @State private var playerError: String?
    @State private var isPlaying = false
    @State private var reload = 0
    @State private var detailTab = 0
    @State private var selectedVideoID: String?
    @State private var showingSignIn = false
    @State private var hasSession: Bool?

    let channel: ChannelSeed?
    var availableChannels: [ChannelSeed] = []

    private var snapshot: ChannelSnapshot? {
        guard let channel else { return nil }
        return store.snapshots[channel.id]
    }

    private var video: LiveVideo? {
        snapshot?.videos.first(where: { $0.id == selectedVideoID }) ?? snapshot?.videos.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                playbackArea
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 220)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .background(Color.newsPlayerBackdrop)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(.primary.opacity(0.08), lineWidth: 1)
                    }

                if let channel {
                    channelInfo(for: channel)

                    if let errorText = playerError ?? store.errors[channel.id] {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(errorText, systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(Color.newsRed)
                            HStack(spacing: 10) {
                                Button("重試") { retry() }
                                if playerError != nil {
                                    Button("Google 登入", action: showSignIn)
                                }
                                Link("在 YouTube 開啟", destination: video?.watchURL ?? channel.channelURL)
                                ShareLink(item: PlaybackDiagnostics.shared.fileURL) {
                                    Label("匯出診斷", systemImage: "square.and.arrow.up")
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.newsRed.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }

                    actionControls(for: channel)
                    liveVideoMenu(for: channel)

                    Picker("頻道詳情", selection: $detailTab) {
                        Text("直播資訊").tag(0)
                        Text("頻道簡介").tag(1)
                        Text("相關頻道").tag(2)
                    }
                    .pickerStyle(.segmented)

                    details(for: channel)
                } else {
                    HStack {
                        Text("尚未選擇頻道")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("點擊右側任一電視台立即播放")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 6)
                }
            }
            .padding(22)
        }
        .task(id: channel?.id) {
            session.pause()
            selectedVideoID = nil
            playerError = nil
            isPlaying = false
            guard let channel else {
                hasSession = nil
                return
            }
            let present = await PlayerWebData.hasYouTubeSession()
            guard !Task.isCancelled else { return }
            hasSession = present
            PlaybackDiagnostics.shared.record("playback_session_checked", fields: ["sessionPresent": String(present)])
            await store.refresh(channel)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { session.pause() }
        }
        .onChange(of: store.activeChannel?.id) { _, id in
            if id != channel?.id { session.pause() }
        }
        .onChange(of: playerConsent) { _, consent in
            if !consent { session.pause() }
        }
        .onDisappear { session.pause() }
        .sheet(isPresented: $showingSignIn) {
            YouTubeSignInView {
                hasSession = true
                store.markSignedIn()
                retry()
            }
        }
    }

    @ViewBuilder
    private var playbackArea: some View {
        if let channel {
            if !playerConsent {
                ZStack {
                    if let backdropURL = video?.thumbnailURL ?? store.thumbnailURL(for: channel) {
                        CachedAsyncImage(url: backdropURL, contentMode: .fill) { Color.clear }
                            .blur(radius: 20)
                            .opacity(0.35)
                    }
                    Color.black.opacity(0.55)
                    VStack(spacing: 14) {
                        Image(systemName: "play.rectangle").font(.system(size: 38, weight: .light))
                        Text("使用 YouTube 官方播放器").font(.headline)
                        Text("載入會連線至 YouTube / Google，並在本 App 保存網站資料，可於設定清除。")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                        HStack(spacing: 20) {
                            Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
                                .foregroundStyle(Color.newsCyan)
                            Button("同意並載入") { playerConsent = true }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.newsRed)
                        }
                        .font(.subheadline)
                    }
                    .foregroundStyle(.white)
                    .padding(28)
                }
            } else if let video, let hasSession {
                YouTubeWebView(
                    videoID: video.id,
                    session: session,
                    signedIn: hasSession,
                    onSignInRequested: showSignIn
                ) { event in
                    switch event {
                    case .ready:
                        playerError = nil
                        isPlaying = false
                    case .state(let state):
                        isPlaying = state == 1
                        if isPlaying {
                            playerError = nil
                            store.didStartPlaying(channel)
                        }
                    case .failed(let message):
                        playerError = message
                        isPlaying = false
                    }
                }
                .id("\(channel.id)-\(video.id)-\(hasSession)-\(reload)")
            } else {
                VStack(spacing: 14) {
                    if hasSession == nil || store.loading.contains(channel.id) {
                        ProgressView().tint(.white)
                        Text("正在尋找直播…").foregroundStyle(.white.opacity(0.85))
                    } else {
                        Image(systemName: "video.slash").font(.system(size: 34, weight: .light))
                        Text("暫時沒有可嵌入的直播").font(.headline)
                        HStack(spacing: 12) {
                            Button("更新直播") { retry() }.buttonStyle(.bordered).tint(.white)
                            Link("在 YouTube 開啟", destination: channel.channelURL)
                                .buttonStyle(.borderedProminent)
                                .tint(Color.newsRed)
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.newsCyan)
                Text("選一台電視台開始觀看")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text("播放器是 YouTube 官方的・點選右側頻道後立即載入")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func channelInfo(for channel: ChannelSeed) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Text(channel.name).font(.title2.bold())
                if video != nil {
                    LiveStatusPill(cached: snapshot?.isFresh != true)
                }
                if isPlaying {
                    HStack(spacing: 5) {
                        Circle().fill(Color.newsStatusOK).frame(width: 7, height: 7)
                        Text("正在播放").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !availableChannels.isEmpty {
                    HStack(spacing: 6) {
                        Button {
                            store.selectAdjacentChannel(offset: -1, in: availableChannels)
                        } label: {
                            Label("上一台", systemImage: "chevron.backward")
                        }
                        .keyboardShortcut("[", modifiers: .command)
                        Button {
                            store.selectAdjacentChannel(offset: 1, in: availableChannels)
                        } label: {
                            Label("下一台", systemImage: "chevron.forward")
                        }
                        .keyboardShortcut("]", modifiers: .command)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            Text(video?.title ?? channel.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let video {
                HStack(spacing: 14) {
                    if let viewers = video.viewerText { Label(viewers, systemImage: "person.fill") }
                    Text("更新於 \(video.fetchedAt.formatted(date: .omitted, time: .shortened))")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func actionControls(for channel: ChannelSeed) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button { store.toggleFavorite(channel) } label: {
                    Label(store.isFavorite(channel) ? "已收藏" : "加入收藏",
                          systemImage: store.isFavorite(channel) ? "heart.fill" : "heart")
                }
                .tint(store.isFavorite(channel) ? Color.newsRed : Color.accentColor)

                Link(destination: video?.watchURL ?? channel.channelURL) {
                    Label("在 YouTube 開啟", systemImage: "arrow.up.right.square")
                }

                Button {
                    let targetURL = video?.watchURL ?? channel.channelURL
                    NewsClipboard.copy(targetURL.absoluteString)
                    store.showToast(String(localized: "已複製直播網址"))
                } label: {
                    Label("複製網址", systemImage: "doc.on.doc")
                }

                ShareLink(item: video?.watchURL ?? channel.channelURL) {
                    Label("分享", systemImage: "square.and.arrow.up")
                }

                Menu {
                    Button("關閉定時") { store.setSleepTimer(minutes: nil) }
                    Button("15 分鐘後暫停") { store.setSleepTimer(minutes: 15) }
                    Button("30 分鐘後暫停") { store.setSleepTimer(minutes: 30) }
                    Button("60 分鐘後暫停") { store.setSleepTimer(minutes: 60) }
                } label: {
                    if let end = store.sleepTimerEnd {
                        Label(end.formatted(date: .omitted, time: .shortened), systemImage: "moon.zzz.fill")
                            .foregroundStyle(Color.newsRed)
                    } else {
                        Label("睡眠定時", systemImage: "moon.zzz")
                    }
                }

                Button { retry() } label: {
                    Label("更新直播", systemImage: "arrow.clockwise")
                }
                .disabled(store.loading.contains(channel.id))
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private func liveVideoMenu(for channel: ChannelSeed) -> some View {
        if let videos = snapshot?.videos, videos.count > 1 {
            Menu {
                ForEach(videos) { next in
                    Button {
                        session.pause()
                        selectedVideoID = next.id
                        playerError = nil
                        isPlaying = false
                    } label: {
                        let suffix = next.viewerText.map { " (\($0))" } ?? ""
                        if video?.id == next.id {
                            Label("\(next.title)\(suffix)", systemImage: "checkmark")
                        } else {
                            Text("\(next.title)\(suffix)")
                        }
                    }
                }
            } label: {
                Label("切換本頻道直播 (\(videos.count))", systemImage: "list.bullet.rectangle")
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private func details(for channel: ChannelSeed) -> some View {
        switch detailTab {
        case 0:
            VStack(alignment: .leading, spacing: 10) {
                Text(video?.title ?? String(localized: "目前未提供直播資訊")).font(.headline)
                Text(video.map { $0.description.isEmpty ? String(localized: "頻道未提供直播說明。") : $0.description } ?? String(localized: "頻道未提供直播說明。"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text("畫質、字幕與全螢幕可在播放器中設定。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case 1:
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(channel.name).font(.headline)
                        Text(channel.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text("本 App 提供獨立的頻道整理與個人收藏功能，並非 YouTube 或各新聞媒體的官方 App。影音與頻道標識屬於各權利人。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        default:
            let related = store.channels.filter { $0.id != channel.id && $0.category == channel.category }
            VStack(spacing: 0) {
                ForEach(related.prefix(6)) { item in
                    HStack(spacing: 12) {
                        ChannelAvatar(channel: item, url: store.thumbnailURL(for: item), size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.headline)
                            Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("播放") {
                            session.pause()
                            store.activeChannel = item
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 10)
                    Divider()
                }
                if related.isEmpty {
                    Text("暫無相關頻道").foregroundStyle(.secondary).padding()
                }
            }
        }
    }

    private func retry() {
        session.pause()
        playerError = nil
        isPlaying = false
        reload += 1
        guard let target = channel ?? store.activeChannel else { return }
        Task { await store.refresh(target, force: true) }
    }

    private func showSignIn() {
        guard !showingSignIn else { return }
        session.pause()
        showingSignIn = true
    }
}
