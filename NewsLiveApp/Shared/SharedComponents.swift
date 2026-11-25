import SwiftUI
import NewsCore

/// 012.tw 風格與頻道識別整合頭像：優先顯示快取的真實台標，未載入前顯示品牌漸層縮寫。
struct ChannelAvatar: View {
    let channel: ChannelSeed
    var url: URL?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(newsHex: channel.color).opacity(0.92), Color(newsHex: channel.color).opacity(0.55)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            CachedAsyncImage(url: url, contentMode: .fill) {
                Text(channel.monogram)
                    .font(.system(size: max(10, size * 0.30), weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(4)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.25)
                .stroke(.primary.opacity(0.08), lineWidth: 0.75)
        }
        .accessibilityHidden(true)
    }
}

struct LiveStatusPill: View {
    var cached = false

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(cached ? Color.secondary : Color.white)
                .frame(width: 5, height: 5)
            Text(cached ? "直播快照" : "LIVE")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(cached ? Color.primary : Color.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(cached ? Color.newsInput : Color.newsRed, in: Capsule())
    }
}

/// 參考 012.tw/tool-tv 的頂部狀態統計條。
struct LiveSummaryBanner: View {
    let totalCount: Int
    let liveCount: Int
    var lastUpdated: Date?

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(liveCount > 0 ? Color.newsStatusOK : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
            Text(liveCount > 0
                 ? "共 \(totalCount) 台（\(liveCount) 台直播中）"
                 : "共 \(totalCount) 台・點擊頻道即時查詢直播")
                .font(.caption.weight(.medium))
                .foregroundStyle(liveCount > 0 ? Color.newsStatusOK : .secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let lastUpdated {
                Text(lastUpdated.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            (liveCount > 0 ? Color.newsStatusOK.opacity(0.11) : Color.newsInput),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(liveCount > 0 ? Color.newsStatusOK.opacity(0.32) : .clear, lineWidth: 1)
        }
    }
}

struct ToastBanner: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.black.opacity(0.84), in: Capsule())
            .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            .padding(.horizontal, 20)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct AddChannelSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var category: ChannelCategory = .taiwan
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    let onAdd: (String, ChannelCategory) async throws -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("輸入 @handle 或 YouTube 頻道網址", text: $input)
                        .autocorrectionDisabled()
                        #if !os(macOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                    Picker("頻道分類", selection: $category) {
                        ForEach(ChannelCategory.allCases) { item in
                            Text(item.localizedTitle).tag(item)
                        }
                    }
                } header: {
                    Text("YouTube 頻道")
                } footer: {
                    Text("支援 @BBCNews、https://www.youtube.com/@NHKWorld 或頻道 ID（UC...）。")
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Color.newsRed)
                    }
                }
            }
            #if os(macOS)
            .formStyle(.grouped)
            .frame(minWidth: 420, minHeight: 260)
            #endif
            .navigationTitle("新增頻道")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "驗證中…" : "加入") {
                        submit()
                    }
                    .disabled(isSubmitting || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func submit() {
        errorMessage = nil
        isSubmitting = true
        Task {
            do {
                try await onAdd(input, category)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}
