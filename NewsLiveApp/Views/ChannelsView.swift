import SwiftUI
import NewsCore

struct ChannelsView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var showingAddChannel = false

    private var displayedChannels: [ChannelSeed] {
        store.orderedChannels(store.filteredChannels)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                CategoryPicker(selection: $store.selectedCategory)

                HStack(spacing: 10) {
                    Text("\(displayedChannels.count) 個頻道")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { store.liveOnly.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Circle().fill(store.liveOnly ? .white : Color.newsLiveCoral).frame(width: 6, height: 6)
                            Text("僅看直播")
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(store.liveOnly ? .white : .primary)
                        .background(store.liveOnly ? Color.newsRed : Color.newsInput, in: Capsule())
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
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.newsInput, in: Capsule())
                    }
                }
                .padding(.horizontal, 20)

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
                            Divider().opacity(0.4)
                        }
                        if displayedChannels.isEmpty {
                            ContentUnavailableView.search(text: store.search)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .refreshable { await store.refresh(displayedChannels, force: true) }
            }
            .navigationTitle("頻道")
            .navigationBarTitleDisplayMode(.large)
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
