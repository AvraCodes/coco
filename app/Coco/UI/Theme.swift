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
