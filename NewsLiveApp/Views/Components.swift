import SwiftUI
import NewsCore

struct ChannelLogo: View {
    let channel: ChannelSeed
    var url: URL?
    var size: CGFloat = 48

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
    @Binding var selection: ChannelCategory?
    var allTitle = String(localized: "全部")

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                chip(allTitle, value: nil)
                ForEach(ChannelCategory.allCases) { chip($0.localizedTitle, value: $0) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
    }

    private func chip(_ title: String, value: ChannelCategory?) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.18)) { selection = value } } label: {
            Text(title)
                .font(.subheadline.weight(selection == value ? .semibold : .medium))
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .foregroundStyle(selection == value ? .white : .primary)
                .background(selection == value ? Color.newsRed : Color(uiColor: .tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == value ? .isSelected : [])
    }
}

struct ChannelRow: View {
    @EnvironmentObject private var store: NewsStore
    let channel: ChannelSeed
    var favoriteAction = true

    private var isSelected: Bool { store.activeChannel?.id == channel.id }

    var body: some View {
        HStack(spacing: 12) {
            Button { store.open(channel) } label: {
                HStack(spacing: 12) {
                    ChannelAvatar(channel: channel, url: store.thumbnailURL(for: channel), size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name)
                            .font(.headline)
                            .foregroundStyle(isSelected ? Color.newsRed : .primary)
                            .lineLimit(1)
                        Text(channel.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            if store.loading.contains(channel.id) {
                                ProgressView().controlSize(.mini)
                            } else if store.isLive(channel) {
                                Image(systemName: "person.fill")
                                    .foregroundStyle(Color.newsRed)
                                    .font(.caption2)
                            }
                            Text(store.statusText(channel))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let snapshot = store.snapshots[channel.id], let video = snapshot.videos.first {
                        CachedAsyncImage(url: video.thumbnailURL, contentMode: .fill) {
                            Color.gray.opacity(0.12)
                        }
                        .frame(width: 96, height: 54)
                        .clipped()
                        .overlay(alignment: .bottomTrailing) {
                            LiveStatusPill(cached: !snapshot.isFresh).padding(4)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        Image(systemName: "play.circle")
                            .font(.title2.weight(.light))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if favoriteAction {
                Button { store.toggleFavorite(channel) } label: {
                    Image(systemName: store.isFavorite(channel) ? "heart.fill" : "heart")
                        .font(.body)
                        .foregroundStyle(store.isFavorite(channel) ? Color.newsRed : .secondary)
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isFavorite(channel) ? "取消收藏 \(channel.name)" : "收藏 \(channel.name)")
            }
        }
        .padding(.vertical, 8)
    }
}

struct SectionHeading: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(title).font(.title3.bold())
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct MessageCard: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.largeTitle.weight(.light)).foregroundStyle(Color.newsRed)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}
