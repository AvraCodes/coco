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
    static let cardRadius: CGFloat = 22
    static let rowRadius: CGFloat = 8
    static let pad: CGFloat = 14
    /// Inset content (a quoted message, a note) follows the corners of the surface around it.
    static let inset = ConcentricRectangle(corners: .concentric(minimum: .fixed(rowRadius)), isUniform: true)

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

/// Floating surface (alert card, code toast, command bar): a real Liquid Glass pane.
/// It also sets the container shape, so inset content can use `ConcentricRectangle()` and stay concentric.
struct GlassSurface: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    /// Only for meaning (severity); nil keeps the glass neutral.
    var tint: Color?
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .containerShape(shape)
            .glassEffect(.regular.tint(tint), in: shape)
    }
}

extension View {
    func glassSurface(radius: CGFloat = Theme.cardRadius, tint: Color? = nil) -> some View {
        modifier(GlassSurface(radius: radius, tint: tint))
    }
}
