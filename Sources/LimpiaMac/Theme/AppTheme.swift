import SwiftUI

enum AppTheme {
    // Deep, luxurious dark plum-indigo canvas inspired by CleanMyMac X / 5
    static let windowBackground = LinearGradient(
        colors: [
            Color(red: 0.11, green: 0.08, blue: 0.22),
            Color(red: 0.14, green: 0.09, blue: 0.29),
            Color(red: 0.09, green: 0.12, blue: 0.26)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let sidebarBackground = Color(red: 0.08, green: 0.06, blue: 0.16).opacity(0.72)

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

    static let cardFill = Color.white.opacity(0.065)
    static let cardBorder = Color.white.opacity(0.11)
    static let cardHoverFill = Color.white.opacity(0.10)
    static let mutedText = Color.white.opacity(0.64)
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
            .foregroundColor(.white)
            .padding(.horizontal, 30)
            .padding(.vertical, 12)
            .background(
                Capsule(style: .continuous)
                    .fill(isDisabled ? AnyShapeStyle(Color.white.opacity(0.15)) : AnyShapeStyle(gradient))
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
        configuration.label
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundColor(.white.opacity(0.92))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.09))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
    }
}
