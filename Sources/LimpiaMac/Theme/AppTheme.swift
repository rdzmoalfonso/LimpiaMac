import SwiftUI
import AppKit

enum AppTheme {
    private static func dynamicColor(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .aqua ? light : dark
        })
    }

    // Adaptive canvas: deep plum-indigo in Dark mode, crisp lavender-slate in Light mode
    static let windowTop = dynamicColor(
        dark: NSColor(red: 0.11, green: 0.08, blue: 0.22, alpha: 1.0),
        light: NSColor(red: 0.96, green: 0.95, blue: 0.99, alpha: 1.0)
    )

    static let windowMid = dynamicColor(
        dark: NSColor(red: 0.14, green: 0.09, blue: 0.29, alpha: 1.0),
        light: NSColor(red: 0.93, green: 0.92, blue: 0.98, alpha: 1.0)
    )

    static let windowBottom = dynamicColor(
        dark: NSColor(red: 0.09, green: 0.12, blue: 0.26, alpha: 1.0),
        light: NSColor(red: 0.90, green: 0.94, blue: 0.98, alpha: 1.0)
    )

    static var windowBackground: LinearGradient {
        LinearGradient(
            colors: [windowTop, windowMid, windowBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static let sidebarBackground = dynamicColor(
        dark: NSColor(red: 0.08, green: 0.06, blue: 0.16, alpha: 0.72),
        light: NSColor(red: 0.91, green: 0.90, blue: 0.96, alpha: 0.78)
    )

    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.96, green: 0.28, blue: 0.62),
            Color(red: 0.64, green: 0.24, blue: 0.98),
            Color(red: 0.20, green: 0.72, blue: 0.98)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let successGradient = LinearGradient(
        colors: [
            Color(red: 0.16, green: 0.86, blue: 0.64),
            Color(red: 0.14, green: 0.62, blue: 0.96)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cardFill = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.065),
        light: NSColor.white.withAlphaComponent(0.72)
    )

    static let cardBorder = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.11),
        light: NSColor(red: 0.20, green: 0.16, blue: 0.34, alpha: 0.12)
    )

    static let cardHoverFill = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.10),
        light: NSColor.white.withAlphaComponent(0.90)
    )

    static let subtleSurface = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.07),
        light: NSColor(red: 0.20, green: 0.16, blue: 0.36, alpha: 0.07)
    )

    static let dividerColor = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.08),
        light: NSColor(red: 0.20, green: 0.16, blue: 0.36, alpha: 0.12)
    )

    static let primaryText = dynamicColor(
        dark: NSColor.white,
        light: NSColor(red: 0.11, green: 0.09, blue: 0.20, alpha: 1.0)
    )

    static let mutedText = dynamicColor(
        dark: NSColor.white.withAlphaComponent(0.64),
        light: NSColor(red: 0.26, green: 0.23, blue: 0.38, alpha: 0.72)
    )

    static let footerBarFill = dynamicColor(
        dark: NSColor.black.withAlphaComponent(0.18),
        light: NSColor.white.withAlphaComponent(0.65)
    )
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AppTheme.cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16, padding: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

struct PrimaryGlowButtonStyle: ButtonStyle {
    var gradient: LinearGradient = AppTheme.heroGradient
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundColor(isDisabled ? AppTheme.mutedText : .white)
            .padding(.horizontal, 30)
            .padding(.vertical, 12)
            .background(
                Capsule(style: .continuous)
                    .fill(isDisabled ? AnyShapeStyle(AppTheme.subtleSurface) : AnyShapeStyle(gradient))
                    .shadow(
                        color: isDisabled ? .clear : Color(red: 0.72, green: 0.28, blue: 0.95).opacity(configuration.isPressed ? 0.25 : 0.45),
                        radius: configuration.isPressed ? 6 : 14,
                        y: configuration.isPressed ? 2 : 6
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryGlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryGlassButtonBody(configuration: configuration)
    }
}

private struct SecondaryGlassButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundColor(AppTheme.primaryText.opacity(isHovered ? 1.0 : 0.90))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? AppTheme.cardHoverFill : (isHovered ? AppTheme.cardHoverFill : AppTheme.subtleSurface))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isHovered ? AppTheme.primaryText.opacity(0.22) : AppTheme.cardBorder, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
