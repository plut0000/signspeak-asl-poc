import Foundation

/// Turns a take into model input, exactly like the training pipeline and the
/// web app (`src/lib/asl-preprocess.ts`): resample to 200 frames, center on the
/// shoulders and scale by shoulder width, then append frame-to-frame velocities.
enum Preprocess {
    static func features(_ clip: LandmarkClip) -> [Float] {
        precondition(clip.frames > 0, "No landmark frames to preprocess.")
        var seq = resample(clip.packed, frames: clip.frames)
        normalizeShoulders(&seq)
        return appendVelocities(seq)
    }

    static func resample(_ packed: [Float], frames: Int) -> [Float] {
        let target = Landmarks.targetLength
        let dim = Landmarks.posDim
        var out = [Float](repeating: 0, count: target * dim)
        if frames == 1 {
            for t in 0..<target { out.replaceSubrange((t * dim)..<((t + 1) * dim), with: packed[0..<dim]) }
            return out
        }
        if frames == target {
            out.replaceSubrange(0..<(target * dim), with: packed[0..<(target * dim)])
            return out
        }
        let last = frames - 1
        for t in 0..<target {
            // Double math, like JavaScript numbers, so the frame split matches the web app.
            let src = Double(t * last) / Double(target - 1)
            let lo = Int(src.rounded(.down))
            let hi = min(lo + 1, last)
            let a = Float(src - Double(lo))
            let dest = t * dim, loOff = lo * dim, hiOff = hi * dim
            for i in 0..<dim {
                out[dest + i] = packed[loOff + i] * (1 - a) + packed[hiOff + i] * a
            }
        }
        return out
    }

    static func normalizeShoulders(_ seq: inout [Float]) {
        let dim = Landmarks.posDim
        for t in 0..<(seq.count / dim) {
            let off = t * dim
            let ls = off + Landmarks.leftShoulder * 3
            let rs = off + Landmarks.rightShoulder * 3
            let cx = (seq[ls] + seq[rs]) * 0.5
            let cy = (seq[ls + 1] + seq[rs + 1]) * 0.5
            let cz = (seq[ls + 2] + seq[rs + 2]) * 0.5
            let dx = Double(seq[ls] - seq[rs]), dy = Double(seq[ls + 1] - seq[rs + 1]), dz = Double(seq[ls + 2] - seq[rs + 2])
            let scale = Float(max((dx * dx + dy * dy + dz * dz).squareRoot(), 1e-6))
            for j in 0..<Landmarks.joints {
                let k = off + j * 3
                seq[k] = (seq[k] - cx) / scale
                seq[k + 1] = (seq[k + 1] - cy) / scale
                seq[k + 2] = (seq[k + 2] - cz) / scale
            }
        }
    }

    static func appendVelocities(_ pos: [Float]) -> [Float] {
        let dim = Landmarks.posDim
        let frames = pos.count / dim
        var out = [Float](repeating: 0, count: frames * Landmarks.featDim)
        for t in 0..<frames {
            let p = t * dim, f = t * Landmarks.featDim
            for i in 0..<dim {
                let v = pos[p + i]
                out[f + i] = v.isFinite ? v : 0
                if t > 0 {
                    let d = v - pos[p - dim + i]
                    out[f + dim + i] = d.isFinite ? d : 0
                }
            }
        }
        return out
    }
}
