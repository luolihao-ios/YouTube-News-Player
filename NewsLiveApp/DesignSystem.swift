import SwiftUI
import NewsCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Color {
    static let newsRed = Color(red: 0.94, green: 0.12, blue: 0.16)
    static let newsCyan = Color(red: 0.13, green: 0.83, blue: 0.93)
    static let newsViolet = Color(red: 0.65, green: 0.55, blue: 0.98)
    static let newsPlayerBackdrop = Color(red: 0.016, green: 0.027, blue: 0.051)
    static let newsStatusOK = Color(red: 0.13, green: 0.77, blue: 0.37)
    static let newsLiveCoral = Color(red: 0.97, green: 0.44, blue: 0.44)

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
        let value = UInt(newsHex, radix: 16) ?? 0x203DA7
        self.init(
            red: Double((value >> 16) & 255) / 255,
            green: Double((value >> 8) & 255) / 255,
            blue: Double(value & 255) / 255
        )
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
