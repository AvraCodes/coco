import CocoCore
import SwiftUI

/// Design tokens. Semantic system colors only, so light/dark/increased-contrast come for free.
enum Theme {
    static let tan = Color(red: 0.784, green: 0.455, blue: 0.227) // #C8743A, Coco's markings
    static let coat = Color(red: 0.110, green: 0.098, blue: 0.090) // #1C1917
    static let eyeWhite = Color(red: 0.969, green: 0.953, blue: 0.922)
    static let tongue = Color(red: 0.886, green: 0.427, blue: 0.482)
    static let danger = Color(nsColor: .systemRed)
    static let caution = Color(nsColor: .systemOrange)
    static let ok = Color(nsColor: .systemGreen)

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

/// Card background: Liquid Glass where available, regular material otherwise.
struct GlassCard: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    func body(content: Content) -> some View {
        content
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func glassCard(radius: CGFloat = Theme.cardRadius) -> some View { modifier(GlassCard(radius: radius)) }
}
