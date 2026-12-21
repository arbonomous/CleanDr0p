import SwiftUI

enum ObsidianTheme {
    static let canvasTop = Color(red: 0.055, green: 0.068, blue: 0.085)
    static let canvasBottom = Color(red: 0.025, green: 0.031, blue: 0.042)

    static let cyan = Color(red: 0.22, green: 0.84, blue: 0.96)
    static let cyanBright = Color(red: 0.50, green: 0.95, blue: 1.0)
    static let teal = Color(red: 0.06, green: 0.60, blue: 0.84)
    static let amber = Color(red: 0.99, green: 0.68, blue: 0.24)
    static let crimson = Color(red: 0.96, green: 0.34, blue: 0.36)
    static let emerald = Color(red: 0.24, green: 0.86, blue: 0.56)

    static let textPrimary = Color.white.opacity(0.95)
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.42)
    static let hairline = Color.white.opacity(0.08)

    static let accentGradient = LinearGradient(
        colors: [cyanBright, cyan, teal],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let primaryButtonGradient = LinearGradient(
        colors: [
            Color(red: 0.26, green: 0.86, blue: 0.98),
            Color(red: 0.08, green: 0.64, blue: 0.88)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

struct ObsidianCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var tint: Color = .white
    var tintOpacity: Double = 0.045
    var highlighted: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background(
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(highlighted ? tintOpacity * 2.1 : tintOpacity * 1.25),
                                Color.black.opacity(0.28)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                highlighted ? ObsidianTheme.cyan.opacity(0.75) : Color.white.opacity(0.18),
                                highlighted ? ObsidianTheme.cyan.opacity(0.22) : Color.white.opacity(0.05)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: highlighted ? 1.25 : 0.9
                    )
                }
            )
            .shadow(
                color: highlighted ? ObsidianTheme.cyan.opacity(0.16) : Color.black.opacity(0.32),
                radius: highlighted ? 14 : 10,
                x: 0,
                y: 4
            )
    }
}

extension View {
    func obsidianCard(
        cornerRadius: CGFloat = 14,
        tint: Color = .white,
        tintOpacity: Double = 0.045,
        highlighted: Bool = false
    ) -> some View {
        modifier(
            ObsidianCardModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity,
                highlighted: highlighted
            )
        )
    }
}

/// Bespoke CleanDr0p droplet silhouette matching the macOS app icon.
struct DropletShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let topY = rect.minY
        let bottomY = rect.maxY

        var path = Path()
        path.move(to: CGPoint(x: cx, y: topY))
        path.addCurve(
            to: CGPoint(x: cx + w * 0.42, y: rect.minY + h * 0.62),
            control1: CGPoint(x: cx + w * 0.09, y: rect.minY + h * 0.20),
            control2: CGPoint(x: cx + w * 0.42, y: rect.minY + h * 0.41)
        )
        path.addCurve(
            to: CGPoint(x: cx, y: bottomY),
            control1: CGPoint(x: cx + w * 0.42, y: rect.minY + h * 0.85),
            control2: CGPoint(x: cx + w * 0.23, y: bottomY)
        )
        path.addCurve(
            to: CGPoint(x: cx - w * 0.42, y: rect.minY + h * 0.62),
            control1: CGPoint(x: cx - w * 0.23, y: bottomY),
            control2: CGPoint(x: cx - w * 0.42, y: rect.minY + h * 0.85)
        )
        path.addCurve(
            to: CGPoint(x: cx, y: topY),
            control1: CGPoint(x: cx - w * 0.42, y: rect.minY + h * 0.41),
            control2: CGPoint(x: cx - w * 0.09, y: rect.minY + h * 0.20)
        )
        path.closeSubpath()
        return path
    }
}

struct CleanDropMark: View {
    var size: CGFloat = 15

    var body: some View {
        ZStack {
            DropletShape()
                .fill(ObsidianTheme.accentGradient)
                .frame(width: size, height: size * 1.16)
                .shadow(color: ObsidianTheme.cyan.opacity(0.45), radius: size * 0.35, y: 1)

            Capsule()
                .fill(Color.white.opacity(0.42))
                .frame(width: size * 0.16, height: size * 0.36)
                .rotationEffect(.degrees(18))
                .offset(x: -size * 0.15, y: size * 0.12)
        }
    }
}

struct KeycapBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.55))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7)
                    )
            )
    }
}
