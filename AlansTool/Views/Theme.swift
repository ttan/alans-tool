import SwiftUI

/// Visual language: a soft pastel wash behind everything, rounded cards for content,
/// Liquid Glass (macOS 26+) only on the floating controls above it.
enum Theme {
    /// Photos box (box A).
    static let photos = Color.pink
    /// GPX box (box B) and the track line on the map.
    static let track = Color.cyan

    static let cardRadius: CGFloat = 20
    static let gap: CGFloat = 14

    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: cardRadius, style: .continuous) }
}

/// The window background: delicate, bright colour for the glass to pick up. Uses system colours
/// at low opacity over the window background, so it adapts to light, dark and Increase Contrast.
struct Backdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strength = (scheme == .dark ? 0.22 : 0.16) * (contrast == .increased ? 0.5 : 1)
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(colors: [Theme.track.opacity(strength), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 900)
            RadialGradient(colors: [Theme.photos.opacity(strength * 0.8), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 700)
            RadialGradient(colors: [Color.mint.opacity(strength * 0.9), .clear],
                           center: .bottom, startRadius: 0, endRadius: 800)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// A content card: rounded, bright and nearly opaque (never glass: content stays in the content layer).
    /// `bordered: false` leaves the edge to an overlay, like the dashed border of an empty drop box.
    func card(tint: Color? = nil, bordered: Bool = true) -> some View {
        background {
            ZStack {
                Theme.card.fill(Color(nsColor: .controlBackgroundColor).opacity(0.82))
                if let tint {
                    Theme.card.fill(LinearGradient(colors: [tint.opacity(0.10), tint.opacity(0.03)],
                                                   startPoint: .top, endPoint: .bottom))
                }
            }
        }
        .overlay {
            if bordered { Theme.card.strokeBorder(.primary.opacity(0.07), lineWidth: 1) }
        }
        .clipShape(Theme.card)
        .shadow(color: .black.opacity(0.05), radius: 14, y: 4)
    }

    /// Liquid Glass on a floating control surface; a material with a hairline before macOS 26.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay { shape.stroke(.primary.opacity(0.1), lineWidth: 1) }
                .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
        }
    }

    /// Glass buttons for secondary actions; bordered before macOS 26.
    @ViewBuilder
    func glassButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// The one prominent, colour-filled action per view.
    @ViewBuilder
    func glassProminentButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}
