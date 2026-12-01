import SwiftUI
import NewsCore

/// 012.tw/tool-tv 風格原位播放器卡片（.tvx-play）：
/// 全螢幕切換與螢幕旋轉期間保持單一永久 videoContainer 節點，避免 WKWebView 銷毀黑屏或中斷播放。
struct PlayerView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    let channel: ChannelSeed?
    var availableChannels: [ChannelSeed] = []
    var compact = false
    var containerSize: CGSize = .zero
    @Binding var isFullscreen: Bool
    @Binding var isNativeFullscreen: Bool

    @StateObject private var session = PlayerSession()
    @AppStorage("playerConsent.v1") private var playerConsent = false
    @State private var isPlaying = false
    @State private var playerError: String?
    @State private var reload = 0
    @State private var selectedVideoID: String?
    @State private var showingSignIn = false
    @State private var showingDetails = false
    @State private var hasSession: Bool?

    init(
        channel: ChannelSeed?,
        availableChannels: [ChannelSeed] = [],
        compact: Bool = false,
        containerSize: CGSize = .zero,
        isFullscreen: Binding<Bool> = .constant(false),
        isNativeFullscreen: Binding<Bool> = .constant(false)
    ) {
        self.channel = channel
        self.availableChannels = availableChannels
        self.compact = compact
        self.containerSize = containerSize
        self._isFullscreen = isFullscreen
        self._isNativeFullscreen = isNativeFullscreen
    }

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    private var snapshot: ChannelSnapshot? {
        guard let channel else { return nil }
        return store.snapshots[channel.id]
    }

    private var video: LiveVideo? {
        snapshot?.videos.first(where: { $0.id == selectedVideoID }) ?? snapshot?.videos.first
    }

    private var resolvedVideoSize: CGSize {
        let baseWidth = containerSize.width > 0 ? containerSize.width : 340
        let availH = max(200, containerSize.height > 0 ? containerSize.height : 360)
        if isFullscreen {
            let availW = max(200, baseWidth - 56)
            let w = min(availW, availH * 16 / 9)
            return CGSize(width: w, height: max(200, w * 9 / 16))
        } else if compact {
            let maxH = max(200, availH * 0.44)
            let w = max(200, min(baseWidth, maxH * 16 / 9))
            return CGSize(width: w, height: max(200, w * 9 / 16))
        } else {
            let maxH = max(200, availH * 0.62)
            let w = max(200, min(baseWidth, maxH * 16 / 9))
            return CGSize(width: w, height: max(200, w * 9 / 16))
        }
    }

    var body: some View {
        let videoSize = resolvedVideoSize
        VStack(alignment: .leading, spacing: isFullscreen ? 0 : 10) {
            HStack(spacing: 0) {
                ZStack {
                    Color.tvVideoWell
                    videoContainer
                        .frame(width: videoSize.width, height: videoSize.height)
                }
                .frame(maxWidth: .infinity)
                .frame(maxHeight: isFullscreen ? .infinity : videoSize.height)
                .background(Color.tvVideoWell)
                .clipShape(RoundedRectangle(cornerRadius: isFullscreen ? 0 : 12, style: .continuous))
                .overlay {
                    if !isFullscreen {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(theme.videoWellBorder, lineWidth: 1)
                    }
                }

                if isFullscreen {
                    fullscreenSideControls
                }
            }
            .frame(maxWidth: .infinity, maxHeight: isFullscreen ? .infinity : nil)

            if !isFullscreen {
                if let channel {
                    nowPlayingSection(for: channel)
                } else {
                    idleFooterSection
                }
            }
        }
        .padding(isFullscreen ? 0 : 12)
        .background {
            if !isFullscreen {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(theme.glassFill)
            }
        }
        .overlay {
            if !isFullscreen {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(theme.glassBorder, lineWidth: 1)
            }
        }
        .task(id: channel?.id) {
            session.pause()
            selectedVideoID = nil
            playerError = nil
            isPlaying = false
            showingDetails = false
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
        .onDisappear {
            if !isNativeFullscreen { session.pause() }
        }
        .fullScreenCover(isPresented: $showingSignIn) {
            YouTubeSignInView {
                hasSession = true
                store.markSignedIn()
                retry()
            }
        }
    }

    private var idleFooterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("尚未選擇頻道")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.mutedText)
            HStack(spacing: 8) {
                Text("在 YouTube 開啟")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.actionText.opacity(0.45))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(theme.actionBg.opacity(0.5), in: Capsule())
                    .overlay {
                        Capsule().stroke(theme.actionBorder.opacity(0.5), lineWidth: 1)
                    }
                Text("複製網址")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.actionText.opacity(0.45))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(theme.actionBg.opacity(0.5), in: Capsule())
                    .overlay {
                        Capsule().stroke(theme.actionBorder.opacity(0.5), lineWidth: 1)
                    }
            }
            .accessibilityHidden(true)
        }
    }

    private var fullscreenSideControls: some View {
        VStack(spacing: 14) {
            Button { toggleFullscreen(false) } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.tvCyanBright)
                    .frame(width: 40, height: 40)
                    .background(Color.tvCyan.opacity(0.16), in: Circle())
                    .overlay {
                        Circle().stroke(Color.tvCyanBright.opacity(0.35), lineWidth: 1)
                    }
            }
            .accessibilityLabel("退出全螢幕")

            if !availableChannels.isEmpty {
                Button {
                    store.selectAdjacentChannel(offset: -1, in: availableChannels)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.10), in: Circle())
                }
                .accessibilityLabel("上一台")

                Button {
                    store.selectAdjacentChannel(offset: 1, in: availableChannels)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.10), in: Circle())
                }
                .accessibilityLabel("下一台")
            }
        }
        .frame(width: 56)
        .padding(.vertical, 12)
        .background(Color.tvVideoWell)
    }

    @ViewBuilder
    private var videoContainer: some View {
        if let channel {
            if !playerConsent {
                consentOverlay(for: channel)
            } else if let video, let hasSession {
                YouTubeWebView(
                    videoID: video.id,
                    session: session,
                    signedIn: hasSession,
                    onSignInRequested: showSignIn,
                    onNativeFullscreenChange: { entering in
                        isNativeFullscreen = entering
                        guard OrientationController.isPhone else { return }
                        if entering {
                            OrientationController.enterLandscape()
                        } else if !isFullscreen {
                            OrientationController.exitLandscape()
                        }
                    },
                    onSwipeFullscreen: { enter in
                        guard OrientationController.isPhone else { return }
                        if enter && !isFullscreen {
                            toggleFullscreen(true)
                        } else if !enter && isFullscreen {
                            toggleFullscreen(false)
                        }
                    }
                ) { event in
                    switch event {
                    case .ready:
                        isPlaying = false
                        playerError = nil
                    case .state(let value):
                        isPlaying = value == 1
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
                VStack(spacing: 10) {
                    if hasSession == nil || store.loading.contains(channel.id) {
                        ProgressView().tint(.tvCyanBright)
                        Text("正在尋找直播…")
                            .font(.subheadline)
                            .foregroundStyle(Color.tvTextLight.opacity(0.85))
                    } else {
                        Image(systemName: "video.slash")
                            .font(.system(size: 28, weight: .light))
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
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.tvCyanBright)
                Text("選一台頻道開始看")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.tvTextLight)
                Text("播放器是 YouTube 官方的・點選下方頻道後立即載入")
                    .font(.caption)
                    .foregroundStyle(Color.tvTextMutedDark)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func consentOverlay(for channel: ChannelSeed) -> some View {
        ZStack {
            if let backdropURL = video?.thumbnailURL ?? store.thumbnailURL(for: channel) {
                CachedAsyncImage(url: backdropURL, contentMode: .fill) { Color.clear }
                    .blur(radius: 18)
                    .opacity(0.28)
            }
            Color.tvVideoWell.opacity(0.76)
            VStack(spacing: 10) {
                Image(systemName: "play.rectangle")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Color.tvCyanBright)
                Text("使用 YouTube 官方播放器")
                    .font(.headline)
                    .foregroundStyle(Color.tvTextLight)
                Text("載入會連線至 YouTube / Google，並在本 App 保存網站資料，可於設定清除。")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.tvTextMutedDark)
                HStack(spacing: 14) {
                    Link("Google 隱私政策", destination: URL(string: "https://policies.google.com/privacy")!)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.tvCyanBright)
                    Button("同意並載入") { playerConsent = true }
                        .buttonStyle(TVCapsuleActionStyle(emphasized: true, compact: true))
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func nowPlayingSection(for channel: ChannelSeed) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(channel.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                if video != nil {
                    LiveStatusPill(cached: snapshot?.isFresh != true)
                }
                if isPlaying {
                    HStack(spacing: 4) {
                        Circle().fill(Color.tvStatusOK).frame(width: 6, height: 6)
                        Text("播放中").font(.caption2).foregroundStyle(theme.statusOKText)
                    }
                }
                Spacer(minLength: 4)
                if !availableChannels.isEmpty {
                    HStack(spacing: 4) {
                        Button {
                            store.selectAdjacentChannel(offset: -1, in: availableChannels)
                        } label: {
                            Image(systemName: "chevron.backward.circle")
                                .font(.title3)
                        }
                        .accessibilityLabel("上一台")
                        Button {
                            store.selectAdjacentChannel(offset: 1, in: availableChannels)
                        } label: {
                            Image(systemName: "chevron.forward.circle")
                                .font(.title3)
                        }
                        .accessibilityLabel("下一台")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.mutedText)
                }
                Button {
                    toggleFullscreen(true)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.actionText)
                        .frame(width: 28, height: 28)
                        .background(theme.actionBg, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全螢幕")
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showingDetails.toggle() }
                } label: {
                    Image(systemName: showingDetails ? "info.circle.fill" : "info.circle")
                        .font(.title3)
                        .foregroundStyle(showingDetails ? theme.accent : theme.mutedText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("直播詳情")
            }

            if let video {
                Text(video.title)
                    .font(.caption)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(showingDetails ? 3 : 1)
                HStack(spacing: 10) {
                    if let viewers = video.viewerText {
                        Label(viewers, systemImage: "person.fill")
                    }
                    Text("更新於 \(video.fetchedAt.formatted(date: .omitted, time: .shortened))")
                }
                .font(.caption2)
                .foregroundStyle(theme.mutedText.opacity(0.8))
            } else {
                Text(channel.subtitle)
                    .font(.caption)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
            }

            if let errorText = playerError ?? store.errors[channel.id] {
                VStack(alignment: .leading, spacing: 8) {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(theme.errorText)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView(.horizontal, showsIndicators: false) {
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
                            ShareLink(item: PlaybackDiagnostics.shared.fileURL) {
                                Label("匯出診斷", systemImage: "square.and.arrow.up")
                                    .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                            }
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.errorBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(theme.errorBorder, lineWidth: 1)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Link(destination: video?.watchURL ?? channel.channelURL) {
                        Label("在 YouTube 開啟", systemImage: "arrow.up.right.square")
                            .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                    }

                    Button {
                        let targetURL = video?.watchURL ?? channel.channelURL
                        NewsClipboard.copy(targetURL.absoluteString)
                        store.showToast(String(localized: "已複製直播網址"))
                    } label: {
                        Label("複製網址", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(TVCapsuleActionStyle(compact: true))

                    Button { store.toggleFavorite(channel) } label: {
                        Label(store.isFavorite(channel) ? "已收藏" : "收藏",
                              systemImage: store.isFavorite(channel) ? "heart.fill" : "heart")
                    }
                    .buttonStyle(TVCapsuleActionStyle(emphasized: store.isFavorite(channel), compact: true))

                    Button { toggleFullscreen(true) } label: {
                        Label("全螢幕", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(TVCapsuleActionStyle(compact: true))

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
                            Label("切換直播 (\(videos.count))", systemImage: "list.bullet.rectangle")
                                .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                        }
                    }

                    ShareLink(item: video?.watchURL ?? channel.channelURL) {
                        Label("分享", systemImage: "square.and.arrow.up")
                            .tvCapsuleLabel(compact: true, colorScheme: colorScheme)
                    }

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
                                Label("定時", systemImage: "moon.zzz")
                            }
                        }
                        .tvCapsuleLabel(emphasized: store.sleepTimerEnd != nil, compact: true, colorScheme: colorScheme)
                    }

                    Button { retry() } label: {
                        Label("更新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(TVCapsuleActionStyle(compact: true))
                    .disabled(store.loading.contains(channel.id))
                }
            }

            if showingDetails {
                VStack(alignment: .leading, spacing: 8) {
                    if let video {
                        Text(video.description.isEmpty ? "頻道未提供直播說明。" : video.description)
                            .font(.caption)
                            .foregroundStyle(theme.mutedText)
                            .textSelection(.enabled)
                    }
                    Text("本 App 提供獨立的頻道整理與個人收藏功能，並非 YouTube 或各新聞媒體的官方 App。畫質、字幕與全螢幕可在播放器中設定。")
                        .font(.caption2)
                        .foregroundStyle(theme.mutedText.opacity(0.8))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.chipBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(theme.chipBorder, lineWidth: 1)
                }
            }
        }
    }

    private func toggleFullscreen(_ enter: Bool) {
        guard channel != nil else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            isFullscreen = enter
        }
        if OrientationController.isPhone {
            if enter {
                OrientationController.enterLandscape()
            } else {
                OrientationController.exitLandscape()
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
