import SwiftUI
import NewsCore

/// macOS 與 visionOS 左側原位播放器玻璃面板（對應 012.tw/tool-tv .tvx-play）：
/// 點選右側電視台後直接在此播放，不切換畫面或彈窗。
struct DesktopPlayerView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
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

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    private var snapshot: ChannelSnapshot? {
        guard let channel else { return nil }
        return store.snapshots[channel.id]
    }

    private var video: LiveVideo? {
        snapshot?.videos.first(where: { $0.id == selectedVideoID }) ?? snapshot?.videos.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    playbackArea
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 220)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .background(Color.tvVideoWell)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(theme.videoWellBorder, lineWidth: 1)
                        }

                    if let channel {
                        channelInfo(for: channel)

                        if let errorText = playerError ?? store.errors[channel.id] {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(errorText, systemImage: "exclamationmark.triangle")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.errorText)
                                HStack(spacing: 8) {
                                    Button("重試") { retry() }
                                        .buttonStyle(TVCapsuleActionStyle(compact: true))
                                    if playerError != nil {
                                        Button("Google 登入", action: showSignIn)
                                            .buttonStyle(TVCapsuleActionStyle(emphasized: true, compact: true))
                                    }
                                    Link(destination: video?.watchURL ?? channel.channelURL) {
                                        Text("在 YouTube 開啟")
                                            .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                                    }
                                    .buttonStyle(.plain)
                                    ShareLink(item: PlaybackDiagnostics.shared.fileURL) {
                                        Label("匯出診斷", systemImage: "square.and.arrow.up")
                                            .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.errorBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(theme.errorBorder, lineWidth: 1)
                            }
                        }

                        actionControls(for: channel)
                        liveVideoMenu(for: channel)
                    } else {
                        idleMetaFooter
                    }

                    Text("播放由 YouTube 官方播放器提供；畫質、字幕與全螢幕可於播放器內控制。")
                        .font(.caption2)
                        .foregroundStyle(theme.mutedText)
                }
                .padding(12)
                .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)

                if let channel {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("頻道詳情", selection: $detailTab) {
                            Text("直播資訊").tag(0)
                            Text("頻道簡介").tag(1)
                            Text("相關頻道").tag(2)
                        }
                        .pickerStyle(.segmented)

                        details(for: channel)
                    }
                    .padding(14)
                    .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)
                }
            }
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
        .onChange(of: store.authState) { _, state in
            guard channel != nil else { return }
            let nextSession = (state == .signedIn)
            if hasSession != nextSession {
                hasSession = nextSession
                if nextSession {
                    retry()
                }
            }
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

    private var idleMetaFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("尚未選擇頻道")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.mutedText)
                Spacer()
                Text("點擊右側任一電視台立即播放")
                    .font(.caption)
                    .foregroundStyle(theme.mutedText.opacity(0.8))
            }

            HStack(spacing: 8) {
                Text("在 YouTube 開啟")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.actionText.opacity(0.45))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(theme.actionBg.opacity(0.5), in: Capsule())
                    .overlay {
                        Capsule().stroke(theme.actionBorder.opacity(0.5), lineWidth: 1)
                    }
                Text("複製網址")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.actionText.opacity(0.45))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(theme.actionBg.opacity(0.5), in: Capsule())
                    .overlay {
                        Capsule().stroke(theme.actionBorder.opacity(0.5), lineWidth: 1)
                    }
            }
            .accessibilityHidden(true)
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
                            .opacity(0.28)
                    }
                    Color.tvVideoWell.opacity(0.76)
                    VStack(spacing: 14) {
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(Color.tvCyanBright)
                        Text("使用 YouTube 官方播放器")
                            .font(.headline)
                            .foregroundStyle(Color.tvTextLight)
                        Text("載入會連線至 YouTube / Google，並在本 App 保存網站資料，可於設定清除。")
                            .font(.subheadline)
                            .foregroundStyle(Color.tvTextMutedDark)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 16) {
                            Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
                                .foregroundStyle(Color.tvCyanBright)
                            Button("同意並載入") { playerConsent = true }
                                .buttonStyle(TVCapsuleActionStyle(emphasized: true))
                        }
                        .font(.subheadline)
                    }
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
                VStack(spacing: 12) {
                    if hasSession == nil || store.loading.contains(channel.id) {
                        ProgressView().tint(.tvCyanBright)
                        Text("正在尋找直播…").foregroundStyle(Color.tvTextLight.opacity(0.85))
                    } else {
                        Image(systemName: "video.slash")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(Color.tvTextMutedDark)
                        Text("暫時沒有可嵌入的直播")
                            .font(.headline)
                            .foregroundStyle(Color.tvTextLight)
                        HStack(spacing: 10) {
                            Button("更新直播") { retry() }
                                .buttonStyle(TVCapsuleActionStyle(compact: true))
                            Link(destination: channel.channelURL) {
                                Text("在 YouTube 開啟")
                                    .tvCapsuleLabel(emphasized: true, compact: true, colorScheme: colorScheme)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.tvCyanBright)
                Text("選一台頻道開始看")
                    .font(.title3.bold())
                    .foregroundStyle(Color.tvTextLight)
                Text("播放器是 YouTube 官方的・點選右側頻道後立即載入")
                    .font(.subheadline)
                    .foregroundStyle(Color.tvTextMutedDark)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func channelInfo(for channel: ChannelSeed) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                Text(channel.name)
                    .font(.title3.bold())
                    .foregroundStyle(theme.primaryText)
                if video != nil {
                    LiveStatusPill(cached: snapshot?.isFresh != true)
                }
                if isPlaying {
                    HStack(spacing: 5) {
                        Circle().fill(Color.tvStatusOK).frame(width: 7, height: 7)
                        Text("正在播放").font(.caption).foregroundStyle(theme.statusOKText)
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
                        .buttonStyle(TVCapsuleActionStyle(compact: true))

                        Button {
                            store.selectAdjacentChannel(offset: 1, in: availableChannels)
                        } label: {
                            Label("下一台", systemImage: "chevron.forward")
                        }
                        .keyboardShortcut("]", modifiers: .command)
                        .buttonStyle(TVCapsuleActionStyle(compact: true))
                    }
                }
            }
            Text(video?.title ?? channel.subtitle)
                .font(.subheadline)
                .foregroundStyle(theme.mutedText)
                .lineLimit(2)
            if let video {
                HStack(spacing: 14) {
                    if let viewers = video.viewerText { Label(viewers, systemImage: "person.fill") }
                    Text("更新於 \(video.fetchedAt.formatted(date: .omitted, time: .shortened))")
                }
                .font(.caption)
                .foregroundStyle(theme.mutedText.opacity(0.85))
            }
        }
    }

    private func actionControls(for channel: ChannelSeed) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Link(destination: video?.watchURL ?? channel.channelURL) {
                    Label("在 YouTube 開啟", systemImage: "arrow.up.right.square")
                        .tvCapsuleLabel(colorScheme: colorScheme)
                }
                .buttonStyle(.plain)

                Button {
                    let targetURL = video?.watchURL ?? channel.channelURL
                    NewsClipboard.copy(targetURL.absoluteString)
                    store.showToast(String(localized: "已複製直播網址"))
                } label: {
                    Label("複製網址", systemImage: "doc.on.doc")
                }
                .buttonStyle(TVCapsuleActionStyle())

                Button { store.toggleFavorite(channel) } label: {
                    Label(store.isFavorite(channel) ? "已收藏" : "加入收藏",
                          systemImage: store.isFavorite(channel) ? "heart.fill" : "heart")
                }
                .buttonStyle(TVCapsuleActionStyle(emphasized: store.isFavorite(channel)))

                ShareLink(item: video?.watchURL ?? channel.channelURL) {
                    Label("分享", systemImage: "square.and.arrow.up")
                        .tvCapsuleLabel(colorScheme: colorScheme)
                }
                .buttonStyle(.plain)

                Menu {
                    Button("關閉定時") { store.setSleepTimer(minutes: nil) }
                    Button("15 分鐘後暫停") { store.setSleepTimer(minutes: 15) }
                    Button("30 分鐘後暫停") { store.setSleepTimer(minutes: 30) }
                    Button("60 分鐘後暫停") { store.setSleepTimer(minutes: 60) }
                } label: {
                    Group {
                        if let end = store.sleepTimerEnd {
                            Label(end.formatted(date: .omitted, time: .shortened), systemImage: "moon.zzz.fill")
                        } else {
                            Label("睡眠定時", systemImage: "moon.zzz")
                        }
                    }
                    .tvCapsuleLabel(emphasized: store.sleepTimerEnd != nil, colorScheme: colorScheme)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button { retry() } label: {
                    Label("更新直播", systemImage: "arrow.clockwise")
                }
                .buttonStyle(TVCapsuleActionStyle())
                .disabled(store.loading.contains(channel.id))
            }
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
                    .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    @ViewBuilder
    private func details(for channel: ChannelSeed) -> some View {
        switch detailTab {
        case 0:
            VStack(alignment: .leading, spacing: 8) {
                Text(video?.title ?? String(localized: "目前未提供直播資訊"))
                    .font(.headline)
                    .foregroundStyle(theme.primaryText)
                Text(video.map { $0.description.isEmpty ? String(localized: "頻道未提供直播說明。") : $0.description } ?? String(localized: "頻道未提供直播說明。"))
                    .font(.subheadline)
                    .foregroundStyle(theme.mutedText)
                    .textSelection(.enabled)
            }
        case 1:
            VStack(alignment: .leading, spacing: 8) {
                Text(channel.name)
                    .font(.headline)
                    .foregroundStyle(theme.primaryText)
                Text("\(channel.category.localizedTitle)・\(channel.subtitle)")
                    .font(.subheadline)
                    .foregroundStyle(theme.mutedText)
                Text("本 App 提供獨立的頻道整理與個人收藏功能，並非 YouTube 或各新聞媒體的官方 App。畫質、字幕與全螢幕可在播放器中設定。")
                    .font(.footnote)
                    .foregroundStyle(theme.mutedText.opacity(0.85))
            }
        default:
            let related = store.channels.filter { $0.id != channel.id && $0.category == channel.category }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 10)], spacing: 10) {
                ForEach(related.isEmpty ? Array(store.channels.prefix(4)) : related) { item in
                    Button { store.activeChannel = item } label: {
                        HStack(spacing: 10) {
                            ChannelAvatar(channel: item, url: store.thumbnailURL(for: item), size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(theme.primaryText)
                                    .lineLimit(1)
                                Text(store.statusText(item))
                                    .font(.caption)
                                    .foregroundStyle(store.isLive(item) ? theme.liveDotColor : theme.mutedText)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(theme.chipBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(theme.chipBorder, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)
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
