import SwiftUI
import NewsCore

struct ChannelLogo: View {
    let channel: ChannelSeed
    var url: URL?
    var size: CGFloat = 40

    var body: some View {
        ChannelAvatar(channel: channel, url: url, size: size)
    }
}

struct LiveBadge: View {
    var cached = false

    var body: some View {
        LiveStatusPill(cached: cached)
    }
}

struct CategoryPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selection: ChannelCategory?
    var allTitle = String(localized: "全部")

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(allTitle, value: nil)
                ForEach(ChannelCategory.allCases) { chip($0.localizedTitle, value: $0) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private func chip(_ title: String, value: ChannelCategory?) -> some View {
        let theme = TVTheme(colorScheme: colorScheme)
        let selected = selection == value
        return Button { withAnimation(.easeInOut(duration: 0.16)) { selection = value } } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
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
}

/// 012.tw/tool-tv 風格頻道清單列（用於頻道頁與收藏頁，無 YouTube 樣式縮略圖）。
struct ChannelRow: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    let channel: ChannelSeed
    var favoriteAction = true

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }
    private var isSelected: Bool { store.activeChannel?.id == channel.id }
    private var snapshot: ChannelSnapshot? { store.snapshots[channel.id] }
    private var liveVideo: LiveVideo? { snapshot?.videos.first }
    private var isLiveNow: Bool { snapshot?.isFresh == true && liveVideo != nil }

    var body: some View {
        HStack(spacing: 10) {
            Button { store.open(channel) } label: {
                HStack(spacing: 11) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? theme.accent : theme.primaryText)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text("\(channel.category.localizedTitle) · YouTube")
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

                    if isLiveNow {
                        LiveStatusPill(cached: false)
                    } else {
                        Image(systemName: "play.circle")
                            .font(.title3.weight(.light))
                            .foregroundStyle(theme.mutedText.opacity(0.65))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if favoriteAction {
                Button { store.toggleFavorite(channel) } label: {
                    Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart")
                        .font(.subheadline)
                        .foregroundStyle(store.isFavorite(channel) ? theme.accent : theme.mutedText.opacity(0.75))
                        .frame(width: 32, height: 38)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isFavorite(channel) ? "取消收藏 \(channel.name)" : "收藏 \(channel.name)")
            }
        }
        .padding(.horizontal, 12)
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

struct SectionHeading: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        let theme = TVTheme(colorScheme: colorScheme)
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(theme.brandGradient)
                .frame(width: 4, height: 17)
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(theme.primaryText)
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(theme.accent)
                }
            }
        }
    }
}

struct MessageCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        let theme = TVTheme(colorScheme: colorScheme)
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title.weight(.light))
                .foregroundStyle(theme.accent)
            Text(title)
                .font(.headline)
                .foregroundStyle(theme.primaryText)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(theme.mutedText)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)
    }
}
