import SwiftUI
import NewsCore

struct ChannelsView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingAddChannel = false

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    private var displayedChannels: [ChannelSeed] {
        store.orderedChannels(store.filteredChannels)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                LiveSummaryBanner(
                    totalCount: store.channels.count,
                    liveCount: store.liveChannels.count,
                    listedCount: displayedChannels.count,
                    lastUpdated: store.latestUpdatedAt
                )
                .padding(.horizontal, 16)
                .padding(.top, 4)

                CategoryPicker(selection: $store.selectedCategory)

                HStack(spacing: 8) {
                    Text("\(displayedChannels.count) 個頻道")
                        .font(.caption)
                        .foregroundStyle(theme.mutedText)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { store.liveOnly.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(theme.liveDotColor).frame(width: 6, height: 6)
                            Text("僅看直播")
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .foregroundStyle(store.liveOnly ? theme.actionText : theme.mutedText)
                        .background(store.liveOnly ? theme.actionBg : theme.chipBg, in: Capsule())
                        .overlay {
                            Capsule()
                                .stroke(store.liveOnly ? theme.actionBorder : theme.chipBorder, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)

                    Menu {
                        ForEach(ChannelSortOrder.allCases) { option in
                            Button {
                                store.sortOrder = option
                            } label: {
                                if store.sortOrder == option {
                                    Label(option.localizedTitle, systemImage: "checkmark")
                                } else {
                                    Text(option.localizedTitle)
                                }
                            }
                        }
                    } label: {
                        Label(store.sortOrder.localizedTitle, systemImage: "arrow.up.arrow.down")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(theme.mutedText)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(theme.chipBg, in: Capsule())
                            .overlay {
                                Capsule().stroke(theme.chipBorder, lineWidth: 1)
                            }
                    }
                }
                .padding(.horizontal, 16)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(displayedChannels) { channel in
                            ChannelRow(channel: channel)
                                .contextMenu {
                                    Button(store.isFavorite(channel) ? "取消收藏" : "加入收藏",
                                           systemImage: store.isFavorite(channel) ? "heart.slash" : "heart") {
                                        store.toggleFavorite(channel)
                                    }
                                    ShareLink(item: channel.channelURL)
                                    Link("在 YouTube 開啟", destination: channel.channelURL)
                                    if store.isCustomChannel(channel) {
                                        Button("移除自訂頻道", systemImage: "trash", role: .destructive) {
                                            store.removeCustomChannel(channel)
                                        }
                                    }
                                }
                            if channel.id != displayedChannels.last?.id {
                                Rectangle()
                                    .fill(theme.rowDivider)
                                    .frame(height: 1)
                            }
                        }
                        if displayedChannels.isEmpty {
                            ContentUnavailableView.search(text: store.search)
                                .padding(.vertical, 32)
                        }
                    }
                    .tvGlassCard(cornerRadius: 16, colorScheme: colorScheme)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .refreshable { await store.refresh(displayedChannels, force: true) }
            }
            .background { TVAmbientBackground() }
            .navigationTitle("頻道")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $store.search, prompt: "搜尋頻道名稱")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAddChannel = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新增頻道")
                }
            }
            .task(id: store.selectedCategory) {
                await store.refreshCategoryIfNeeded(store.selectedCategory)
            }
            .sheet(isPresented: $showingAddChannel) {
                AddChannelSheet { input, category in
                    _ = try await store.addCustomChannel(input: input, category: category)
                }
            }
        }
    }
}
