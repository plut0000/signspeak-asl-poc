import SwiftUI
import UIKit

enum Theme {
    static let background = Color(red: 0.06, green: 0.07, blue: 0.09)
    static let card = Color(red: 0.11, green: 0.12, blue: 0.15)
    static let cardRaised = Color(red: 0.16, green: 0.17, blue: 0.21)
    static let line = Color.white.opacity(0.08)
    static let muted = Color.white.opacity(0.62)
    static let success = Color(red: 0.44, green: 0.85, blue: 0.29)
    static let danger = Color(red: 0.97, green: 0.44, blue: 0.44)
    static let flame = Color(red: 1.0, green: 0.62, blue: 0.2)
    static let gold = Color(red: 1.0, green: 0.8, blue: 0.25)
    static let signal = Color(red: 0.44, green: 0.85, blue: 0.29)
    static let trace = Color(red: 0.22, green: 0.74, blue: 0.97)
    static let berry = Color(red: 0.96, green: 0.45, blue: 0.71)

    static func color(_ unit: UnitColor) -> Color {
        switch unit {
        case .signal: return signal
        case .trace: return trace
        case .berry: return berry
        }
    }
}

/// A chunky, tactile button: a solid face on a darker base that it presses into.
struct ChunkyButtonStyle: ButtonStyle {
    var color: Color = Theme.success
    var textColor: Color = .black
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.headline.weight(.heavy))
            .textCase(.uppercase)
            .kerning(0.6)
            .foregroundStyle(filled ? textColor : color)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 18)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(filled ? color : Theme.card)
                    .overlay {
                        if !filled {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 2)
                        }
                    }
            }
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(filled ? color.blended(with: .black, 0.35) : Color.black.opacity(0.5))
                    .offset(y: pressed ? 0 : 4)
            }
            .offset(y: pressed ? 4 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.7), value: pressed)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == ChunkyButtonStyle {
    static var chunky: ChunkyButtonStyle { ChunkyButtonStyle() }
    static func chunky(_ color: Color, text: Color = .black) -> ChunkyButtonStyle { ChunkyButtonStyle(color: color, textColor: text) }
    static var chunkyQuiet: ChunkyButtonStyle { ChunkyButtonStyle(color: .white, filled: false) }
}

extension Color {
    /// Simple sRGB blend that works on every OS version the app supports.
    func blended(with other: Color, _ amount: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(amount)
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t),
                     blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1 + (a2 - a1) * t))
    }
}
