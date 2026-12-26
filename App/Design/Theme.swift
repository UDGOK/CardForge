import SwiftUI

extension Color {
    /// Resolves per appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }

    static let stage = Color(light: 0xE9EAED, dark: 0x0B0B0D)
    static let stageGlow = Color(light: 0xFFFFFF, dark: 0x232529)
    static let silver = Color(light: 0x4A4E55, dark: 0xC9CDD4)
    static let hairline = Color(light: 0xCFD2D7, dark: 0x2C2E33)
}

/// A room lit from above, behind everything.
struct StageBackground: View {
    var body: some View {
        GeometryReader { g in
            Color.stage.overlay {
                RadialGradient(colors: [.stageGlow, .stageGlow.opacity(0)], center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: max(g.size.width, 1) * 0.7)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// Liquid Glass on macOS 26 and later, a matching material before that.
    @ViewBuilder func glassPanel(cornerRadius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            // Behind the content, not around it: menus inside a glass view draw their labels for a light background.
            background { Color.clear.glassEffect(.regular, in: shape) }
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay { shape.strokeBorder(.white.opacity(0.10)) }
        }
    }

    /// For screens that show their own large title.
    @ViewBuilder func hidesToolbarTitle(_ hidden: Bool) -> some View {
        if #available(macOS 15, *) { toolbar(removing: hidden ? .title : nil) } else { self }
    }

    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    /// The proportions of a real card, with its corners.
    func cardShape(width: CGFloat) -> some View {
        clipShape(RoundedRectangle(cornerRadius: width * 3.18 / 85.6, style: .continuous))
    }
}

extension Font {
    static let display = Font.system(size: 34, weight: .semibold).width(.expanded)
    static let sectionTitle = Font.system(size: 17, weight: .semibold).width(.expanded)
}

struct ScreenTitle<Trailing: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.display).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).font(.title3).foregroundStyle(.secondary) }
            }
            Spacer()
            trailing
        }
    }
}

extension ScreenTitle where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

struct EmptyMessage<Actions: View>: View {
    var symbol: String
    var title: String
    var message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView { Label(title, systemImage: symbol) } description: { Text(message) } actions: { actions }
    }
}
