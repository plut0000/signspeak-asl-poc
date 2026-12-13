import SwiftUI
import UIKit

/// SignSpeak's look: Apple's own system surfaces (light and dark), one blue
/// accent taken from the Deaf flag, and signs set as ASL glosses in New York,
/// the way ASL is written down.
enum Theme {
    /// Deaf-flag blue.
    static let accent = dynamic(light: 0x1F5EBF, dark: 0x6E9BFF)
    static let teal = dynamic(light: 0x0E7C78, dark: 0x4FD1C5)
    static let plum = dynamic(light: 0x7E3A96, dark: 0xC58AF0)
    static let xp = dynamic(light: 0xB7791F, dark: 0xFFD166)

    static let success = Color(.systemGreen)
    static let danger = Color(.systemRed)
    static let streak = Color(.systemOrange)

    static let background = Color(.systemGroupedBackground)
    static let surface = Color(.secondarySystemGroupedBackground)
    static let fill = Color(.tertiarySystemFill)
    static let line = Color(.separator)

    static func color(_ unit: UnitColor) -> Color {
        switch unit {
        case .signal: return accent
        case .trace: return teal
        case .berry: return plum
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// An ASL gloss (HELLO, WHAT): New York, set in capitals by convention.
    static func gloss(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

/// How a sign is written in the app: its gloss in capitals, without the
/// dataset's variant number (WHAT1 → WHAT).
struct Gloss: View {
    let sign: String
    var size: CGFloat = 34
    var weight: Font.Weight = .semibold

    var body: some View {
        Text(Course.sign(sign).word.uppercased())
            .font(.gloss(size, weight: weight))
            .tracking(size * 0.04)
            .accessibilityLabel(Course.sign(sign).word)
    }
}

extension View {
    /// The one main action on a screen: a full-width capsule button.
    func primaryAction(_ tint: Color = Theme.accent) -> some View {
        self.buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(tint)
    }

    /// A secondary action next to the primary one.
    func secondaryAction() -> some View {
        self.buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.secondary)
    }
}

/// Full-width label for action buttons.
struct ActionLabel: View {
    let title: String
    var body: some View {
        Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
    }
}
