import Foundation

/// Splits a take into single signs at pauses (both wrists still, or no hands),
/// with sliding windows for long motion. A port of the web app's
/// `src/lib/sign-segmentation.ts`; the Linux checks compare the two.
enum Segmentation {
    struct Segment: Equatable { let start: Int; let end: Int; let handFrames: Int }

    static let defaultFps = 1000.0 / 66.0
    static let maxSegmentFrames = 120
    static let maxSignRunMs = 4000.0
    static let slidingWindowMs = 2000.0
    static let slidingStrideMs = 1000.0
    static let minPauseMs = 400.0
    static let minMotionMs = 280.0
    static let segmentPadMs = 280.0
    static let minSignMs = 600.0
    static let smoothMs = 200.0
    static let minPauseSpeed = 0.3
    static let maxPauseSpeed = 0.6
    static let pauseSpeedRatio = 0.25
    private static let eps = 1e-6
    private static let handSlots = [Landmarks.leftHandOffset, Landmarks.rightHandOffset]

    static func segments(_ clip: LandmarkClip, fps fpsIn: Double?) -> [Segment] {
        let frames = clip.frames
        let packed = clip.packed
        let fps = (fpsIn ?? 0) > 0 ? fpsIn! : defaultFps
        func toFrames(_ ms: Double) -> Int { Int((ms * fps / 1000).rounded(.toNearestOrAwayFromZero)) }
        let minPause = max(2, toFrames(minPauseMs))
        let minMotion = max(2, toFrames(minMotionMs))
        let pad = toFrames(segmentPadMs)
        let minSign = max(Landmarks.minFrames, toFrames(minSignMs))
        let maxRun = min(maxSegmentFrames, max(minSign, toFrames(maxSignRunMs)))
        let window = min(maxSegmentFrames, max(minSign, toFrames(slidingWindowMs)))
        let stride = min(window, max(1, toFrames(slidingStrideMs)))

        let present = handPresence(packed, frames)
        var anyHand = [UInt8](repeating: 0, count: frames)
        for t in 0..<frames { anyHand[t] = present[0][t] | present[1][t] }

        let (speed, tracked) = wristSpeeds(packed, frames, present, fps, minPause)
        let pauseSpeed = pauseThreshold(speed, tracked)
        var still = [UInt8](repeating: 0, count: frames)
        for t in 0..<frames { still[t] = (anyHand[t] == 0 || speed[t] < pauseSpeed) ? 1 : 0 }
        for (a, b) in runs(still, 0) where b - a < minMotion {
            for t in a..<b { still[t] = 1 }
        }

        let pauses = runs(still, 1).filter { $0.1 - $0.0 >= minPause } + [(frames, frames)]
        var segments: [Segment] = []
        var cursor = 0
        for (pauseStart, pauseEnd) in pauses {
            if pauseStart > cursor {
                let motionStart = cursor, motionEnd = pauseStart
                if motionEnd - motionStart >= minSign {
                    var start = max(0, motionStart - pad)
                    var end = min(frames, motionEnd + pad)
                    let trimmed = trimUntrackedEdges(start, end, anyHand)
                    if trimmed.1 - trimmed.0 >= minSign { start = trimmed.0; end = trimmed.1 }
                    if let last = segments.last { start = max(start, last.end) }
                    if end - start >= minSign {
                        let pieces = end - start > maxRun ? slidingWindows(start, end, window, stride) : [(start, end)]
                        for (a, b) in pieces {
                            segments.append(Segment(start: a, end: b, handFrames: anyHand[a..<b].reduce(0) { $0 + Int($1) }))
                        }
                    }
                }
            }
            cursor = pauseEnd
        }
        return segments
    }

    private static func handPresence(_ packed: [Float], _ frames: Int) -> [[UInt8]] {
        handSlots.map { slot in
            (0..<frames).map { t in
                let from = t * Landmarks.posDim + slot * 3
                for i in from..<(from + Landmarks.handJoints * 3) where packed[i] != 0 { return 1 }
                return 0
            }
        }
    }

    private static func shoulderScale(_ packed: [Float], _ frames: Int) -> Double {
        var widths: [Double] = []
        for t in 0..<frames {
            let ls = t * Landmarks.posDim + Landmarks.leftShoulder * 3
            let rs = t * Landmarks.posDim + Landmarks.rightShoulder * 3
            let w = hypot(Double(packed[ls] - packed[rs]), Double(packed[ls + 1] - packed[rs + 1]))
            if w > eps { widths.append(w) }
        }
        guard !widths.isEmpty else { return eps }
        widths.sort()
        return widths[widths.count / 2]
    }

    private static func wristSpeeds(_ packed: [Float], _ frames: Int, _ present: [[UInt8]], _ fps: Double, _ maxGap: Int) -> ([Double], [UInt8]) {
        let scale = shoulderScale(packed, frames)
        let half = Int((fps * smoothMs / 2000).rounded(.down))
        var speed = [Double](repeating: 0, count: frames)
        var tracked = [UInt8](repeating: 0, count: frames)
        for (index, slot) in handSlots.enumerated() {
            let has = present[index]
            var x = [Double](repeating: 0, count: frames)
            var y = [Double](repeating: 0, count: frames)
            for t in 0..<frames where has[t] != 0 {
                var radius = 0
                while radius < half, t - radius - 1 >= 0, t + radius + 1 < frames,
                      has[t - radius - 1] != 0, has[t + radius + 1] != 0 {
                    radius += 1
                }
                var sx = 0.0, sy = 0.0
                for u in (t - radius)...(t + radius) {
                    let off = u * Landmarks.posDim + slot * 3
                    sx += Double(packed[off]); sy += Double(packed[off + 1])
                }
                x[t] = sx / Double(2 * radius + 1)
                y[t] = sy / Double(2 * radius + 1)
            }
            var previous = -1
            for t in 0..<frames where has[t] != 0 {
                let gap = t - previous
                if previous >= 0 && gap <= maxGap {
                    tracked[t] = 1
                    let value = hypot(x[t] - x[previous], y[t] - y[previous]) / scale / Double(gap) * fps
                    if value > speed[t] { speed[t] = value }
                }
                previous = t
            }
        }
        return (speed, tracked)
    }

    private static func pauseThreshold(_ speed: [Double], _ tracked: [UInt8]) -> Double {
        var values: [Double] = []
        for t in 0..<speed.count where tracked[t] != 0 { values.append(speed[t]) }
        guard !values.isEmpty else { return minPauseSpeed }
        values.sort()
        let p90 = values[min(values.count - 1, Int(Double(values.count) * 0.9))]
        return min(maxPauseSpeed, max(minPauseSpeed, p90 * pauseSpeedRatio))
    }

    private static func runs(_ mask: [UInt8], _ value: UInt8) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        var start = -1
        for t in 0...mask.count {
            let on = t < mask.count && mask[t] == value
            if on && start < 0 { start = t }
            if !on && start >= 0 { out.append((start, t)); start = -1 }
        }
        return out
    }

    private static func slidingWindows(_ start: Int, _ end: Int, _ window: Int, _ stride: Int) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        var from = start
        while from + window < end { out.append((from, from + window)); from += stride }
        out.append((max(start, end - window), end))
        return out
    }

    private static func trimUntrackedEdges(_ start: Int, _ end: Int, _ anyHand: [UInt8]) -> (Int, Int) {
        var from = start, to = end
        while from < to && anyHand[from] == 0 { from += 1 }
        while to > from && anyHand[to - 1] == 0 { to -= 1 }
        return (from, to)
    }
}
