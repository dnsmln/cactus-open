import SwiftUI

// The Cactus design system: color/font/shape tokens and the card & pill
// chrome built from them. Like Copy.swift, this file is compiled into more
// than one target (the main app and the CactusShare extension) so the share
// sheet renders with the same design language as the app.

// MARK: - Design tokens

extension Color {
    static let c000 = Color(red: 16/255, green: 16/255, blue: 16/255)
    static let c010 = Color(red: 28/255, green: 28/255, blue: 30/255)
    static let c020 = Color(red: 44/255, green: 44/255, blue: 46/255)
    static let c025 = Color(red: 60/255, green: 60/255, blue: 60/255)
    static let c075 = Color(red: 167/255, green: 167/255, blue: 167/255)
    static let c100 = Color(red: 1, green: 1, blue: 1)

    static let cYellow = Color(red: 236/255, green: 193/255, blue: 0/255)
}

// MARK: - Font helpers
//
// Every token resolves through a Dynamic Type text style so the whole app
// scales with the user's text size using the style's own metrics
// (caption 12, footnote 13, callout 16, body 17, title2 22, largeTitle 34).

extension Font {
    static let display       = Font.system(.largeTitle, weight: .semibold)
    static let sectionHeader = Font.system(.title2, weight: .bold)
    static let mono          = Font.system(.caption, design: .monospaced)
    static let hint          = Font.system(.footnote)
    static let label         = Font.system(.footnote, weight: .semibold)
    static let cardHeader    = Font.system(.callout)
    static let action        = Font.system(.callout, weight: .semibold)
    static let value         = Font.system(.body, weight: .semibold)
    static let prose         = Font.system(.body)
}

// MARK: - Radius & Spacing tokens
//
// Shape semantics — one meaning per shape, everywhere:
//   Radius.card    → surfaces (cards, banners)
//   Radius.button  → rectangular buttons
//   Capsule        → pills and chips (status pills, selection pills, chips,
//                    full-width action rows, round icon buttons)
// All rounded rectangles use `.continuous` corners so our curvature matches
// the system's (and Liquid Glass's) squircle look.
//
// Concentric nesting: a shape sitting flush inside a card should use
// cornerRadius = Radius.card − its inset. Card surfaces declare
// `.containerShape`, so a future flush-nested shape can simply use
// `ConcentricRectangle()` (iOS 26) and derive that automatically.

enum Radius {
    static let card: CGFloat = 28
    static let button: CGFloat = 12
}

enum Spacing {
    static let cardPad: CGFloat = 20
    static let cardInner: CGFloat = 16
    static let sm: CGFloat = 8
}

// MARK: - Card & pill chrome

/// Hairline white-on-dark border used by every card.
private struct CardBorderModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .stroke(Color.c100.opacity(0.05), lineWidth: 1)
        )
    }
}

/// Background + clip + border. Use when a card needs its own padding/layout.
/// Declares the card as a container shape so nested views can derive
/// concentric corners (`ConcentricRectangle`) instead of hardcoding radii.
private struct CardSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.c010)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .containerShape(.rect(cornerRadius: Radius.card, style: .continuous))
            .cardBorder()
    }
}

/// Standard card chrome: padding + cardSurface.
private struct CardStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Spacing.cardPad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
    }
}

/// Warm-tinted surface for cards in a heightened state — the same elliptical
/// glow + border recipe wherever it appears. Today its one wearer is the
/// Set in stone card (a light grey glow while the choice is armed); the tint
/// parameter keeps the recipe reusable for future banners.
private struct WarmCardSurfaceModifier: ViewModifier {
    var tint: Color = .cYellow

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Color.c010
                    EllipticalGradient(
                        stops: [
                            .init(color: tint.opacity(0.2), location: 0),
                            .init(color: .clear, location: 0.89),
                        ],
                        center: .bottom,
                        startRadiusFraction: 0,
                        endRadiusFraction: 1.0
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .containerShape(.rect(cornerRadius: Radius.card, style: .continuous))
            .cardBorder()
    }
}

/// Capsule pill chrome — padding + faint background + hairline border. The
/// padding is the only thing that varies: status pills sit tight, while a pill
/// that is a real action (the take-a-moment card's) sizes up around its label.
private struct PillChromeModifier: ViewModifier {
    var horizontal: CGFloat = Spacing.cardInner
    var vertical: CGFloat = Spacing.sm

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .background(Color.c020.opacity(0.2))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.c100.opacity(0.05), lineWidth: 1))
    }
}

extension View {
    func cardBorder()      -> some View { modifier(CardBorderModifier())      }
    func cardSurface()     -> some View { modifier(CardSurfaceModifier())     }
    func cardStyle()       -> some View { modifier(CardStyleModifier())       }
    func warmCardSurface(tint: Color = .cYellow) -> some View { modifier(WarmCardSurfaceModifier(tint: tint)) }
    /// A card that switches between the plain and warm surfaces in place — the
    /// Set in stone card heats up while the choice is armed, instead of a
    /// separate banner appearing below it.
    @ViewBuilder func cardSurface(warm: Bool, tint: Color = .cYellow) -> some View {
        if warm { warmCardSurface(tint: tint) } else { cardSurface() }
    }
    func pillChrome(
        horizontal: CGFloat = Spacing.cardInner,
        vertical: CGFloat = Spacing.sm
    ) -> some View {
        modifier(PillChromeModifier(horizontal: horizontal, vertical: vertical))
    }
}
