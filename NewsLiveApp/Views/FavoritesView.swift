import SwiftUI
import NewsCore

struct FavoritesView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var recommendationOffset = 0

    private var theme: TVTheme { TVTheme(colorScheme: colorScheme) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.favoriteChannels.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "heart")
                                .font(.largeTitle.weight(.light))
                                .foregroundStyle(theme.accent)
                            Text("把關心的新聞，放在一起")
                                .font(.headline)
                                .foregroundStyle(theme.primaryText)
                            Text("點擊頻道旁的愛心，下次就能快速收看。")
                                .font(.subheadline)
                                .foregroundStyle(theme.mutedText)
                                .multilineTextAlignment(.center)
                            Button("探索頻道") { store.browse() }
                                .buttonStyle(TVCapsuleActionStyle(emphasized: true))
                                .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .listRowSeparator(.hidden)
                        .listRowBackground(theme.glassFill)
                    }
                    ForEach(store.favoriteChannels) { channel in
                        ChannelRow(channel: channel, favoriteAction: false)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(theme.glassFill)
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.toggleFavorite(channel)
                                } label: {
                                    Label("取消收藏", systemImage: "heart.slash")
                                }
                            }
                    }
                    .onDelete { store.removeFavorites(at: $0) }
                    .onMove { store.moveFavorites(from: $0, to: $1) }
                } footer: {
                    if !store.favoriteChannels.isEmpty {
                        Text("收藏僅保存在此裝置；點擊編輯可拖動排序。")
                    }
                }

                if !store.recommendations.isEmpty {
                    Section {
                        ForEach(Array(rotatedRecommendations.prefix(3))) { channel in
                            ChannelRow(channel: channel)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(theme.glassFill)
                        }
                    } header: {
                        HStack {
                            Text("推薦頻道")
                                .font(.headline)
                                .foregroundStyle(theme.primaryText)
                            Spacer()
                            Button { recommendationOffset += 3 } label: {
                                Label("換一批", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.caption)
                                    .foregroundStyle(theme.accent)
                            }
                        }
                        .textCase(nil)
                        .padding(.vertical, 6)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background { TVAmbientBackground() }
            .navigationTitle("我的收藏")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.favoriteChannels.isEmpty { EditButton().tint(theme.accent) }
            }
            .refreshable { await store.refresh(store.favoriteChannels, force: true) }
        }
    }

    private var rotatedRecommendations: [NewsCore.ChannelSeed] {
        let items = store.recommendations
        guard !items.isEmpty else { return [] }
        let offset = recommendationOffset % items.count
        return Array(items[offset...]) + Array(items[..<offset])
    }
}
