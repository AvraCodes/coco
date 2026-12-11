import SwiftUI

// MARK: List primitives

/// A titled group of rows in one rounded container: the only container style on the home page.
struct ListSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline))
        }
    }
}

struct ListRow<Accessory: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    var subtitle: String?
    var chevron: String?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            accessory
            if let chevron {
                Image(systemName: chevron).font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension ListRow where Accessory == EmptyView {
    init(symbol: String, tint: Color, title: String, subtitle: String? = nil, chevron: String? = nil) {
        self.init(symbol: symbol, tint: tint, title: title, subtitle: subtitle, chevron: chevron) { EmptyView() }
    }
}

struct IconBadge: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(0.15), in: Circle())
            .accessibilityHidden(true)
    }
}

struct RowDivider: View {
    var body: some View { Theme.hairline.frame(height: 1).padding(.leading, 52) }
}

/// Rows that act as buttons get a quiet hover/press wash instead of button chrome.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowHover(pressed: configuration.isPressed) { configuration.label }
    }
}

private struct RowHover<Label: View>: View {
    let pressed: Bool
    @ViewBuilder var label: Label
    @State private var hovering = false
    var body: some View {
        label
            .background(Color.primary.opacity(pressed ? 0.08 : hovering ? 0.04 : 0))
            .onHover { hovering = $0 }
    }
}

// An alert as a list row. Open, it shows the exact words that gave it away and the decisions.
