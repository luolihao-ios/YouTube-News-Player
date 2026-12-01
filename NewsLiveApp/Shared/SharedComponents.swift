import SwiftUI
import NewsCore

/// 012.tw/tool-tv 風格頻道方塊頭像：天青→淡紫漸層基底配深色縮寫，若已取得真實台標則柔和呈現。
struct ChannelAvatar: View {
    let channel: ChannelSeed
    var url: URL?
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.tvAvatarStart, .tvAvatarEnd],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            CachedAsyncImage(url: url, contentMode: .fill) {
                Text(shortGlyph)
                    .font(.system(size: max(10, size * 0.42), weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                    .foregroundStyle(Color.tvAvatarInk)
                    .padding(3)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(6, size * 0.25), style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: max(6, size * 0.25), style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 0.75)
        }
        .accessibilityHidden(true)
    }

    private var shortGlyph: String {
        let trimmed = channel.monogram.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return String(channel.name.prefix(1))
    }
}

/// 012.tw/tool-tv 風格直播狀態膠囊（對應 .tvx-now .live）：柔光半透明珊瑚紅邊框膠囊，非實心大紅方塊。
struct LiveStatusPill: View {
    @Environment(\.colorScheme) private var colorScheme
    var cached = false

    var body: some View {
        let theme = TVTheme(colorScheme: colorScheme)
        HStack(spacing: 4) {
            Circle()
                .fill(cached ? theme.mutedText : theme.liveDotColor)
                .frame(width: 5.5, height: 5.5)
            Text(cached ? "直播快照" : "直播中")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(cached ? theme.mutedText : theme.livePillText)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(cached ? theme.chipBg : theme.livePillBg, in: Capsule())
        .overlay {
            Capsule()
                .stroke(cached ? theme.chipBorder : theme.livePillBorder, lineWidth: 1)
        }
    }
}

/// 012.tw/tool-tv 風格頂部翡翠綠狀態統計條（對應 .tvx-stat.ok）。
struct LiveSummaryBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    let totalCount: Int
    let liveCount: Int
    var listedCount: Int? = nil
    var lastUpdated: Date?

    var body: some View {
        let theme = TVTheme(colorScheme: colorScheme)
        let shown = listedCount ?? totalCount
        HStack(spacing: 8) {
            Circle()
                .fill(liveCount > 0 ? Color.tvStatusOK : theme.mutedText.opacity(0.6))
                .frame(width: 7, height: 7)
            Text(summaryText(shown: shown))
                .font(.caption.weight(.medium))
                .foregroundStyle(liveCount > 0 ? theme.statusOKText : theme.mutedText)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let lastUpdated {
                Text(lastUpdated.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(liveCount > 0 ? theme.statusOKText.opacity(0.75) : theme.mutedText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            (liveCount > 0 ? theme.statusOKBg : theme.chipBg),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(liveCount > 0 ? theme.statusOKBorder : theme.chipBorder, lineWidth: 1)
        }
    }

    private func summaryText(shown: Int) -> String {
        if liveCount > 0 {
            if shown != totalCount {
                return String(localized: "共 \(totalCount) 台（\(liveCount) 台直播中），已列出 \(shown) 台")
            }
            return String(localized: "共 \(totalCount) 台（\(liveCount) 台直播中）")
        }
        return String(localized: "共 \(totalCount) 台・點擊頻道即時查詢直播")
    }
}

struct ToastBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    let message: String

    var body: some View {
        let theme = TVTheme(colorScheme: colorScheme)
        HStack(spacing: 7) {
            Circle()
                .fill(Color.tvCyan)
                .frame(width: 6, height: 6)
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.primaryText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(theme.panelSurface, in: Capsule())
        .overlay {
            Capsule()
                .stroke(theme.actionBorder, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.32), radius: 14, y: 6)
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
                            .foregroundStyle(Color.tvDanger)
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
