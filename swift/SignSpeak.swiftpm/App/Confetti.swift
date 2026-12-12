import SwiftUI

/// A one-shot confetti burst. Skipped when Reduce Motion is on.
struct ConfettiView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private struct Piece {
        let x: Double, drift: Double, speed: Double, spin: Double, size: Double, delay: Double, color: Color
    }

    private let pieces: [Piece] = (0..<120).map { _ in
        Piece(x: .random(in: 0...1), drift: .random(in: -0.25...0.25), speed: .random(in: 0.45...0.9),
              spin: .random(in: -8...8), size: .random(in: 6...12), delay: .random(in: 0...0.35),
              color: [Theme.success, Theme.trace, Theme.berry, Theme.gold, Theme.flame, .white].randomElement()!)
    }

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSince(start)
                    for piece in pieces {
                        let life = t - piece.delay
                        guard life > 0, life < 3.2 else { continue }
                        let x = (piece.x + piece.drift * life) * size.width
                        let y = -20 + (piece.speed * life + 0.35 * life * life) * size.height * 0.55
                        guard y < size.height + 20 else { continue }
                        var ctx = context
                        ctx.translateBy(x: x, y: y)
                        ctx.rotate(by: .radians(piece.spin * life))
                        ctx.opacity = max(0, min(1, 3.2 - life))
                        ctx.fill(Path(roundedRect: CGRect(x: -piece.size / 2, y: -piece.size / 4, width: piece.size, height: piece.size / 2), cornerRadius: 1.5),
                                 with: .color(piece.color))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
