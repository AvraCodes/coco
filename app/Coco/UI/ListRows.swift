import SwiftUI

// MARK: Menu-style primitives (the language of macOS menu bar extras: Wi-Fi, Bluetooth, Control Center)

/// A group of rows with an optional small heading. No box: sections are separated by `MenuDivider`.
struct MenuSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 3)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }.padding(.horizontal, 5)
        }
    }
}

/// One line (plus an optional quiet second line): monochrome symbol, title, trailing detail.
struct MenuRow<Accessory: View>: View {
    var symbol: String?
    var tint: Color = .secondary
    let title: String
    var subtitle: String?
    var chevron = false
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(tint)
                    .frame(width: 18).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13)).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            accessory
            if chevron {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, subtitle == nil ? 5 : 4)
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension MenuRow where Accessory == EmptyView {
    init(symbol: String? = nil, tint: Color = .secondary, title: String, subtitle: String? = nil, chevron: Bool = false) {
        self.init(symbol: symbol, tint: tint, title: title, subtitle: subtitle, chevron: chevron) { EmptyView() }
    }
}

extension MenuRow where Accessory == Text {
    /// A row with a quiet trailing value ("11:02", "Nothing today").
    init(symbol: String? = nil, tint: Color = .secondary, title: String, subtitle: String? = nil, detail: String,
         chevron: Bool = false)
    {
        self.init(symbol: symbol, tint: tint, title: title, subtitle: subtitle, chevron: chevron) {
            Text(detail).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

struct MenuDivider: View {
    var body: some View { Divider().padding(.horizontal, 14).padding(.vertical, 5) }
}

/// Rows that act as buttons get the inset rounded hover of a menu item, never button chrome.
struct MenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuHover(pressed: configuration.isPressed) { configuration.label }
    }
}

private struct MenuHover<Label: View>: View {
    let pressed: Bool
    @ViewBuilder var label: Label
    @State private var hovering = false
    var body: some View {
        label
            .background(Color.primary.opacity(pressed ? 0.12 : hovering ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onHover { hovering = $0 }
    }
}
