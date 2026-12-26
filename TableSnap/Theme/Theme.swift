import SwiftUI
import UIKit

// MARK: - Color System
//
// "Ledger" palette — a deep teal-emerald that reads as "spreadsheet" at a glance
// (without copying Microsoft's Excel green), paired with a warm amber for Pro
// and cool slate neutrals. Every token has a tuned dark-mode variant.

extension Color {
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// Primary brand / interactive color
    static let brand = dynamic(light: 0x0E7A70, dark: 0x2DD4BF)
    /// Gradient stops for hero surfaces
    static let brandDeep = dynamic(light: 0x0B6E65, dark: 0x0F766E)
    static let brandBright = dynamic(light: 0x18B39E, dark: 0x14B8A6)
    /// Tinted fills
    static let brandSoft = dynamic(light: 0xE3F2F0, dark: 0x123A36)
    /// Text-mode secondary hue
    static let textModeBlue = dynamic(light: 0x3B82F6, dark: 0x60A5FA)
    static let textModeSoft = dynamic(light: 0xE8F0FE, dark: 0x16263F)
    /// Pro / monetization
    static let proAmber = Color(UIColor(hex: 0xF59E0B))
    static let proOrange = Color(UIColor(hex: 0xF97316))
    /// Neutrals
    static let canvas = dynamic(light: 0xF4F5F7, dark: 0x000000)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x151517)
    static let fillMuted = dynamic(light: 0xEEF0F3, dark: 0x232326)
    static let fillSubtle = dynamic(light: 0xF7F8FA, dark: 0x1B1B1E)
    static let ink = dynamic(light: 0x0F172A, dark: 0xF8FAFC)
    static let inkSecondary = dynamic(light: 0x64748B, dark: 0xA1A1AA)
    static let inkTertiary = dynamic(light: 0x94A3B8, dark: 0x71717A)
    static let hairline = dynamic(light: 0xE2E5EA, dark: 0x2A2A2E)
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

enum Theme {
    static let heroGradient = LinearGradient(
        colors: [.brandDeep, .brand, .brandBright],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let proGradient = LinearGradient(
        colors: [.proAmber, .proOrange],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let cardRadius: CGFloat = 20
}

// MARK: - Surfaces

struct CardStyle: ViewModifier {
    var padding: CGFloat
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.hairline.opacity(0.6), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
    }
}

extension View {
    func cardStyle(padding: CGFloat = 16, radius: CGFloat = Theme.cardRadius) -> some View {
        modifier(CardStyle(padding: padding, radius: radius))
    }
}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Subtle graph-paper texture used on hero surfaces.
struct GridPattern: Shape {
    var spacing: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x: CGFloat = 0
        while x <= rect.width {
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))
            x += spacing
        }
        var y: CGFloat = 0
        while y <= rect.height {
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y))
            y += spacing
        }
        return path
    }
}

// MARK: - Components

struct ProBadge: View {
    var active: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "crown.fill").font(.caption2.bold())
            Text("PRO").font(.caption.weight(.heavy)).tracking(0.3)
        }
        .padding(.horizontal, 11)
        .frame(height: 30)
        .foregroundStyle(active ? Color.brand : .white)
        .background {
            if active {
                Capsule().fill(Color.brandSoft)
            } else {
                Capsule().fill(Theme.proGradient)
                    .shadow(color: Color.proOrange.opacity(0.3), radius: 6, y: 3)
            }
        }
    }
}

struct Tag: View {
    let text: String
    var systemImage: String? = nil
    var highlighted: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.bold))
            }
            Text(text).font(.caption.weight(.bold)).monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .foregroundStyle(highlighted ? Color.brand : Color.inkSecondary)
        .background(highlighted ? Color.brandSoft : Color.fillMuted, in: Capsule())
    }
}

/// Paper-like thumbnail that hints at the document type.
struct DocThumbnail: View {
    let mode: ScanMode
    var size: CGSize = CGSize(width: 50, height: 56)

    private var tint: Color { mode == .table ? .brand : .textModeBlue }
    private var bg: Color { mode == .table ? .brandSoft : .textModeSoft }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(bg)
            if mode == .table {
                VStack(spacing: 3.5) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(tint.opacity(row == 0 ? 1 : 0.32))
                                    .frame(height: 5)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
            } else {
                let widths: [CGFloat] = [0.7, 1, 0.85, 1, 0.55]
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(widths.indices, id: \.self) { i in
                        Capsule()
                            .fill(tint.opacity(i == 0 ? 1 : 0.45))
                            .frame(width: (size.width - 18) * widths[i], height: 4)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

struct ToastView: View {
    let message: String
    var systemImage: String = "checkmark.circle.fill"

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage)
            Text(message)
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(Color.surface)
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .background(Color.ink.opacity(0.92), in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
