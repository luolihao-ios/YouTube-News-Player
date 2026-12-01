import SwiftUI
import NewsCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Color {
    // MARK: - 012.tw/tool-tv Midnight Liquid Glass Palette
    static let tvBgTop = Color(red: 0.016, green: 0.024, blue: 0.051)       // #04060D
    static let tvBgMid = Color(red: 0.031, green: 0.051, blue: 0.102)       // #080D1A
    static let tvBgBottom = Color(red: 0.020, green: 0.027, blue: 0.059)    // #05070F
    static let tvVideoWell = Color(red: 0.016, green: 0.027, blue: 0.051)   // #04070D

    static let tvCyan = Color(red: 0.133, green: 0.827, blue: 0.933)        // #22D3EE
    static let tvCyanBright = Color(red: 0.404, green: 0.910, blue: 0.976)  // #67E8F9
    static let tvCyanDeep = Color(red: 0.031, green: 0.569, blue: 0.698)    // #0891B2
    static let tvViolet = Color(red: 0.655, green: 0.545, blue: 0.980)      // #A78BFA
    static let tvMagenta = Color(red: 0.957, green: 0.447, blue: 0.714)     // #F472B6

    static let tvAvatarStart = Color(red: 0.490, green: 0.827, blue: 0.988) // #7DD3FC
    static let tvAvatarEnd = Color(red: 0.769, green: 0.710, blue: 0.992)   // #C4B5FD
    static let tvAvatarInk = Color(red: 0.008, green: 0.071, blue: 0.114)   // #02121D

    static let tvTextLight = Color(red: 0.933, green: 0.957, blue: 1.000)   // #EEF4FF
    static let tvTextMutedDark = Color(red: 0.604, green: 0.663, blue: 0.776) // #9AA9C6

    static let tvStatusOK = Color(red: 0.133, green: 0.773, blue: 0.369)    // #22C55E
    static let tvStatusOKTextDark = Color(red: 0.733, green: 0.969, blue: 0.816) // #BBF7D0
    static let tvStatusOKTextLight = Color(red: 0.082, green: 0.502, blue: 0.239) // #15803D

    static let tvLiveDot = Color(red: 0.988, green: 0.647, blue: 0.647)     // #FCA5A5
    static let tvLiveDotLight = Color(red: 0.863, green: 0.149, blue: 0.149) // #DC2626
    static let tvLivePillTextDark = Color(red: 0.996, green: 0.792, blue: 0.792) // #FECACA
    static let tvDanger = Color(red: 0.984, green: 0.443, blue: 0.522)      // #FB7185

    // Legacy semantic aliases mapped to the non-YouTube Midnight Glass palette
    static let newsRed = tvCyan
    static let newsCyan = tvCyan
    static let newsViolet = tvViolet
    static let newsPlayerBackdrop = tvVideoWell
    static let newsStatusOK = tvStatusOK
    static let newsLiveCoral = tvLiveDot

    #if os(macOS)
    static let newsBackground = Color(nsColor: .windowBackgroundColor)
    static let newsSurface = Color(nsColor: .controlBackgroundColor)
    static let newsSecondarySurface = Color(nsColor: .underPageBackgroundColor)
    static let newsInput = Color(nsColor: .quaternaryLabelColor).opacity(0.14)
    #else
    static let newsBackground = Color(uiColor: .systemGroupedBackground)
    static let newsSurface = Color(uiColor: .systemBackground)
    static let newsSecondarySurface = Color(uiColor: .secondarySystemGroupedBackground)
    static let newsInput = Color(uiColor: .tertiarySystemFill)
    #endif

    init(newsHex: String) {
        let value = UInt(newsHex, radix: 16) ?? 0x22D3EE
        self.init(
            red: Double((value >> 16) & 255) / 255,
            green: Double((value >> 8) & 255) / 255,
            blue: Double(value & 255) / 255
        )
    }
}

/// 012.tw/tool-tv 風格自適應色票（預設深色午夜液態玻璃，淺色模式亦保持青藍風格，不模仿 YouTube 紅白配色）。
struct TVTheme {
    let colorScheme: ColorScheme
    private var isDark: Bool { colorScheme == .dark }

    var accent: Color { isDark ? .tvCyanBright : .tvCyanDeep }
    var primaryText: Color { isDark ? .tvTextLight : Color(red: 0.06, green: 0.09, blue: 0.16) }
    var mutedText: Color { isDark ? .tvTextMutedDark : Color(red: 0.35, green: 0.42, blue: 0.53) }

    var headerFill: Color {
        isDark ? Color.tvBgMid.opacity(0.92) : Color.white.opacity(0.90)
    }
    var headerBorder: Color {
        isDark ? Color.white.opacity(0.13) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.08)
    }

    var heroGradient: [Color] {
        isDark
            ? [Color(red: 0.055, green: 0.102, blue: 0.204).opacity(0.80), Color.tvCyan.opacity(0.08)]
            : [Color(red: 0.91, green: 0.97, blue: 1.00), Color(red: 0.95, green: 0.93, blue: 1.00)]
    }
    var heroBorder: Color {
        isDark ? Color(red: 0.220, green: 0.741, blue: 0.973).opacity(0.25) : Color.tvCyanDeep.opacity(0.24)
    }

    var glassFill: Color {
        isDark ? Color(red: 0.580, green: 0.639, blue: 0.722).opacity(0.06) : Color.white.opacity(0.86)
    }
    var glassBorder: Color {
        isDark ? Color(red: 0.580, green: 0.639, blue: 0.722).opacity(0.22) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.11)
    }
    var listBorder: Color {
        isDark ? Color(red: 0.580, green: 0.639, blue: 0.722).opacity(0.16) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.10)
    }
    var rowDivider: Color {
        isDark ? Color(red: 0.580, green: 0.639, blue: 0.722).opacity(0.12) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.08)
    }
    var videoWellBorder: Color {
        isDark ? Color(red: 0.580, green: 0.639, blue: 0.722).opacity(0.20) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.16)
    }
    var panelSurface: Color {
        isDark ? Color(red: 0.102, green: 0.145, blue: 0.235).opacity(0.85) : Color.white.opacity(0.94)
    }

    var actionBg: Color {
        isDark ? Color.tvCyan.opacity(0.12) : Color.tvCyanDeep.opacity(0.10)
    }
    var actionBorder: Color {
        isDark ? Color(red: 0.220, green: 0.741, blue: 0.973).opacity(0.35) : Color.tvCyanDeep.opacity(0.30)
    }
    var actionText: Color {
        isDark ? .tvCyanBright : .tvCyanDeep
    }

    var chipBg: Color {
        isDark ? Color.white.opacity(0.06) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.06)
    }
    var chipBorder: Color {
        isDark ? Color.white.opacity(0.13) : Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.10)
    }

    var selectedRowBg: Color {
        isDark ? Color.tvCyan.opacity(0.16) : Color.tvCyanDeep.opacity(0.11)
    }
    var selectedBar: Color {
        isDark ? .tvCyanBright : .tvCyanDeep
    }

    var statusOKBg: Color {
        isDark ? Color.tvStatusOK.opacity(0.09) : Color.tvStatusOK.opacity(0.10)
    }
    var statusOKBorder: Color {
        isDark ? Color.tvStatusOK.opacity(0.42) : Color.tvStatusOK.opacity(0.36)
    }
    var statusOKText: Color {
        isDark ? .tvStatusOKTextDark : .tvStatusOKTextLight
    }

    var liveDotColor: Color {
        isDark ? .tvLiveDot : .tvLiveDotLight
    }
    var livePillBg: Color {
        isDark ? Color(red: 0.937, green: 0.267, blue: 0.267).opacity(0.18) : Color(red: 0.937, green: 0.267, blue: 0.267).opacity(0.12)
    }
    var livePillBorder: Color {
        isDark ? Color(red: 0.937, green: 0.267, blue: 0.267).opacity(0.45) : Color(red: 0.86, green: 0.15, blue: 0.15).opacity(0.32)
    }
    var livePillText: Color {
        isDark ? .tvLivePillTextDark : Color(red: 0.78, green: 0.12, blue: 0.16)
    }

    var errorBg: Color {
        Color.tvDanger.opacity(isDark ? 0.10 : 0.11)
    }
    var errorBorder: Color {
        Color.tvDanger.opacity(isDark ? 0.45 : 0.35)
    }
    var errorText: Color {
        isDark ? .tvLivePillTextDark : Color(red: 0.78, green: 0.12, blue: 0.18)
    }

    var brandGradient: LinearGradient {
        LinearGradient(
            colors: [.tvCyan, .tvViolet],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// 012.tw/tool-tv 招牌深空午夜漸層與青／紫／洋紅環境光暈背景。
struct TVAmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if colorScheme == .dark {
                LinearGradient(
                    stops: [
                        .init(color: .tvBgTop, location: 0.0),
                        .init(color: .tvBgMid, location: 0.55),
                        .init(color: .tvBgBottom, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                GeometryReader { proxy in
                    let w = max(proxy.size.width, 320)
                    let h = max(proxy.size.height, 480)
                    ZStack {
                        RadialGradient(
                            colors: [Color.tvCyan.opacity(0.16), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.75
                        )
                        .frame(width: w * 1.4, height: h * 0.9)
                        .position(x: w * 0.82, y: -h * 0.08)

                        RadialGradient(
                            colors: [Color.tvViolet.opacity(0.15), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.65
                        )
                        .frame(width: w * 1.2, height: h * 0.85)
                        .position(x: -w * 0.06, y: h * 0.22)

                        RadialGradient(
                            colors: [Color.tvMagenta.opacity(0.09), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.55
                        )
                        .frame(width: w, height: h * 0.7)
                        .position(x: w * 0.65, y: h * 1.04)
                    }
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.97, blue: 1.00),
                        Color(red: 0.96, green: 0.96, blue: 0.99),
                        Color(red: 0.93, green: 0.96, blue: 0.99)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .ignoresSafeArea()
    }
}

/// 012.tw/tool-tv 圓角液態玻璃標誌（青紫漸層，非紅底白標）。
struct TVBrandMark: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.tvCyan, .tvViolet],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(Color.tvAvatarInk)
        }
        .frame(width: size, height: size)
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .stroke(.white.opacity(0.28), lineWidth: 0.75)
        }
        .accessibilityHidden(true)
    }
}

/// 012.tw/tool-tv 風格青色玻璃膠囊按鈕樣式（對應 .tvx-act）。
struct TVCapsuleActionStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    var emphasized = false
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = TVTheme(colorScheme: colorScheme)
        configuration.label
            .font((compact ? Font.caption : Font.caption.weight(.semibold)))
            .fontWeight(.semibold)
            .foregroundStyle(emphasized ? Color.tvAvatarInk : theme.actionText)
            .padding(.horizontal, compact ? 11 : 13)
            .padding(.vertical, compact ? 6 : 8)
            .background {
                if emphasized {
                    Capsule().fill(theme.brandGradient)
                } else {
                    Capsule().fill(theme.actionBg)
                }
            }
            .overlay {
                Capsule()
                    .stroke(emphasized ? Color.white.opacity(0.22) : theme.actionBorder, lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    /// 012.tw/tool-tv 風格半透明玻璃容器（對應 .tvx-play 與 .tvx-side）。
    func tvGlassCard(cornerRadius: CGFloat = 16, colorScheme: ColorScheme) -> some View {
        let theme = TVTheme(colorScheme: colorScheme)
        return self
            .background(theme.glassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.glassBorder, lineWidth: 1)
            }
    }

    /// 012.tw/tool-tv 風格青色玻璃膠囊視覺修飾（適用於 Link、ShareLink、Menu 標籤，確保 iOS／macOS／visionOS 一致）。
    func tvCapsuleLabel(emphasized: Bool = false, compact: Bool = false, colorScheme: ColorScheme) -> some View {
        let theme = TVTheme(colorScheme: colorScheme)
        return self
            .font(.caption.weight(.semibold))
            .foregroundStyle(emphasized ? Color.tvAvatarInk : theme.actionText)
            .padding(.horizontal, compact ? 11 : 13)
            .padding(.vertical, compact ? 6 : 8)
            .background {
                if emphasized {
                    Capsule().fill(theme.brandGradient)
                } else {
                    Capsule().fill(theme.actionBg)
                }
            }
            .overlay {
                Capsule()
                    .stroke(emphasized ? Color.white.opacity(0.22) : theme.actionBorder, lineWidth: 1)
            }
    }
}

extension ChannelCategory {
    var localizedTitle: String {
        String(localized: String.LocalizationValue(rawValue))
    }
}

enum NewsClipboard {
    static func copy(_ text: String) {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}
