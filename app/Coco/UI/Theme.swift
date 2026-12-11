import AppKit
import CocoCore
import SwiftUI

/// Design tokens. Semantic system colors only, so light/dark/increased-contrast come for free.
enum Theme {
    static let tan = Color(red: 0.878, green: 0.537, blue: 0.227) // #E0893A, Coco's markings
    static let coat = Color(red: 0.247, green: 0.247, blue: 0.247) // #3F3F3F
    static let tongue = Color(red: 0.918, green: 0.353, blue: 0.278) // #EA5A47
    static let danger = Color(nsColor: .systemRed)
    static let caution = Color(nsColor: .systemOrange)
    static let ok = Color(nsColor: .systemGreen)
    /// Warm paper ground under everything; cards sit on it in white (light) or lifted charcoal (dark).
    /// Coco's coat: the header band, same in light and dark.
    static let charcoal = Color(red: 0.149, green: 0.133, blue: 0.122)
    static let ground = dynamic(light: NSColor(srgbRed: 0.969, green: 0.953, blue: 0.933, alpha: 1),
                                dark: NSColor(srgbRed: 0.118, green: 0.110, blue: 0.102, alpha: 1))
    static let card = dynamic(light: .white, dark: NSColor(srgbRed: 0.173, green: 0.161, blue: 0.149, alpha: 1))
    static let hairline = dynamic(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.08))

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light })
    }

    static let cardRadius: CGFloat = 14
    static let rowRadius: CGFloat = 8
    static let pad: CGFloat = 14

    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.72)
    static let gentle = Animation.spring(response: 0.5, dampingFraction: 0.85)
}

extension ThreatLevelStyle {
    static func of(_ level: ThreatLevel) -> ThreatLevelStyle {
        switch level {
        case .scam: ThreatLevelStyle(title: "Likely scam", tint: Theme.danger, symbol: "exclamationmark.shield.fill")
        case .suspicious: ThreatLevelStyle(title: "Be careful", tint: Theme.caution, symbol: "exclamationmark.triangle.fill")
        case .safe: ThreatLevelStyle(title: "Looks fine", tint: Theme.ok, symbol: "checkmark.shield.fill")
        }
    }
}

struct ThreatLevelStyle {
    let title: String
    let tint: Color
    let symbol: String
}

/// Card: solid surface on the warm ground with a hairline edge and a soft shadow. Floating panels add glass outside.
struct GlassCard: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Theme.card, in: shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
    }
}

extension View {
    func glassCard(radius: CGFloat = Theme.cardRadius) -> some View { modifier(GlassCard(radius: radius)) }
}
