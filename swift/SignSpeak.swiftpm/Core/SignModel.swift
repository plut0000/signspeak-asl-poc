import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// The ASL Citizen 200-sign BiLSTM (v3.0.1), run on device with no server and
/// no network. Same network as the web app's ONNX file:
///   Linear 450→128 + ReLU → 2-layer bidirectional LSTM (128) → attention pool → Linear 256→200.
/// The weights are exported by `swift/tools/export_weights.py`, which checks
/// them against onnxruntime. Matrix math uses Accelerate (vDSP) on Apple
/// devices; a plain loop is used elsewhere (the Linux checks).
final class SignModel: @unchecked Sendable {  // immutable after init
    static let classes = 200
    private static let hidden = 128

    let labels: [String]
    private let indexOfLabel: [String: Int]

    // Stored transposed (in × out) so every product is a row-major A·B.
    private let projT: [Float], projB: [Float]
    private let layers: [[Direction]]   // [layer][forward, reverse]
    private let attnW: [Float]
    private let headT: [Float], headB: [Float]

    private struct Direction {
        let wihT: [Float]   // in × 512
        let whhT: [Float]   // 128 × 512
        let bias: [Float]   // 512, gate order i, f, g, o
        let inputSize: Int
    }

    enum LoadError: Error, CustomStringConvertible {
        case missing(String), corrupt(String)
        var description: String {
            switch self {
            case .missing(let name): return "Missing \(name) in the app bundle."
            case .corrupt(let why): return "The sign model file is damaged (\(why))."
            }
        }
    }

    init(weights: Data, labels labelData: Data) throws {
        let labels = try JSONDecoder().decode([String].self, from: labelData)
        guard labels.count == Self.classes else { throw LoadError.corrupt("expected 200 labels") }
        self.labels = labels
        var index: [String: Int] = [:]
        for (i, label) in labels.enumerated() { index[label] = i }
        indexOfLabel = index

        guard weights.count > 12, String(decoding: weights.prefix(4), as: UTF8.self) == "SSBL" else {
            throw LoadError.corrupt("bad header")
        }
        let version = weights.readUInt32(at: 4), count = Int(weights.readUInt32(at: 8))
        guard version == 1, weights.count == 12 + count * 4 else { throw LoadError.corrupt("bad size") }
        var floats = [Float](repeating: 0, count: count)
        _ = floats.withUnsafeMutableBytes { weights.copyBytes(to: $0, from: 12..<weights.count) }
        // The file is little-endian, as is every Apple device.

        var cursor = 0
        func take(_ n: Int) throws -> [Float] {
            guard cursor + n <= floats.count else { throw LoadError.corrupt("too short") }
            defer { cursor += n }
            return Array(floats[cursor..<(cursor + n)])
        }
        let h = Self.hidden
        projT = transpose(try take(128 * 450), rows: 128, cols: 450)
        projB = try take(128)
        var layers: [[Direction]] = []
        for layer in 0..<2 {
            let input = layer == 0 ? 128 : 256
            var dirs: [Direction] = []
            for _ in 0..<2 {
                let wih = try take(4 * h * input), whh = try take(4 * h * h), bias = try take(4 * h)
                dirs.append(Direction(wihT: transpose(wih, rows: 4 * h, cols: input),
                                      whhT: transpose(whh, rows: 4 * h, cols: h),
                                      bias: bias, inputSize: input))
            }
            layers.append(dirs)
        }
        self.layers = layers
        attnW = try take(256)
        _ = try take(1)   // attention bias: no effect after softmax
        headT = transpose(try take(200 * 256), rows: 200, cols: 256)
        headB = try take(200)
        guard cursor == floats.count else { throw LoadError.corrupt("extra data") }
    }

    func index(of gloss: String) -> Int? { indexOfLabel[gloss] }

    /// Raw scores for each of the 200 signs. `features` is 200 × 450.
    func logits(_ features: [Float]) -> [Float] {
        let T = Landmarks.targetLength, h = Self.hidden
        precondition(features.count == T * Landmarks.featDim)
        var x = matmul(features, projT, m: T, k: Landmarks.featDim, n: 128)
        for t in 0..<T { for j in 0..<128 { x[t * 128 + j] = max(0, x[t * 128 + j] + projB[j]) } }
        var width = 128
        for layer in layers {
            let fwd = run(layer[0], x, steps: T, reverse: false)
            let rev = run(layer[1], x, steps: T, reverse: true)
            var next = [Float](repeating: 0, count: T * 2 * h)
            for t in 0..<T {
                for j in 0..<h {
                    next[t * 2 * h + j] = fwd[t * h + j]
                    next[t * 2 * h + h + j] = rev[t * h + j]
                }
            }
            x = next
            width = 2 * h
        }
        // Attention pool over time (its bias shifts every score equally, so softmax ignores it).
        var scores = matmul(x, attnW, m: T, k: width, n: 1)
        let top = scores.max() ?? 0
        var total: Float = 0
        for t in 0..<T { scores[t] = exp(scores[t] - top); total += scores[t] }
        var pooled = [Float](repeating: 0, count: width)
        for t in 0..<T {
            let a = scores[t] / total
            for j in 0..<width { pooled[j] += x[t * width + j] * a }
        }
        var out = matmul(pooled, headT, m: 1, k: width, n: Self.classes)
        for j in 0..<Self.classes { out[j] += headB[j] }
        return out
    }

    /// Softmax over the 200 signs.
    func probabilities(_ features: [Float]) -> [Float] {
        let z = logits(features)
        let top = z.max() ?? 0
        let e = z.map { exp($0 - top) }
        let sum = e.reduce(0, +)
        return e.map { $0 / sum }
    }

    private func run(_ d: Direction, _ x: [Float], steps T: Int, reverse: Bool) -> [Float] {
        let h = Self.hidden, g4 = 4 * h
        let gx = matmul(x, d.wihT, m: T, k: d.inputSize, n: g4)
        var hState = [Float](repeating: 0, count: h)
        var cState = [Float](repeating: 0, count: h)
        var out = [Float](repeating: 0, count: T * h)
        for step in 0..<T {
            let t = reverse ? T - 1 - step : step
            let gh = matmul(hState, d.whhT, m: 1, k: h, n: g4)
            for j in 0..<h {
                let base = t * g4
                let i = sigmoid(gx[base + j] + gh[j] + d.bias[j])
                let f = sigmoid(gx[base + h + j] + gh[h + j] + d.bias[h + j])
                let g = tanh(gx[base + 2 * h + j] + gh[2 * h + j] + d.bias[2 * h + j])
                let o = sigmoid(gx[base + 3 * h + j] + gh[3 * h + j] + d.bias[3 * h + j])
                cState[j] = f * cState[j] + i * g
                hState[j] = o * tanh(cState[j])
            }
            out.replaceSubrange((t * h)..<((t + 1) * h), with: hState)
        }
        return out
    }
}

@inline(__always) private func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }

private func transpose(_ a: [Float], rows: Int, cols: Int) -> [Float] {
    var out = [Float](repeating: 0, count: a.count)
    for r in 0..<rows { for c in 0..<cols { out[c * rows + r] = a[r * cols + c] } }
    return out
}

/// C (m × n) = A (m × k) · B (k × n), all row-major.
func matmul(_ a: [Float], _ b: [Float], m: Int, k: Int, n: Int) -> [Float] {
    var c = [Float](repeating: 0, count: m * n)
    #if canImport(Accelerate)
    a.withUnsafeBufferPointer { pa in
        b.withUnsafeBufferPointer { pb in
            c.withUnsafeMutableBufferPointer { pc in
                vDSP_mmul(pa.baseAddress!, 1, pb.baseAddress!, 1, pc.baseAddress!, 1,
                          vDSP_Length(m), vDSP_Length(n), vDSP_Length(k))
            }
        }
    }
    #else
    a.withUnsafeBufferPointer { pa in
        b.withUnsafeBufferPointer { pb in
            c.withUnsafeMutableBufferPointer { pc in
                for i in 0..<m {
                    for p in 0..<k {
                        let v = pa[i * k + p]
                        if v == 0 { continue }
                        let row = p * n, outRow = i * n
                        for j in 0..<n { pc[outRow + j] += v * pb[row + j] }
                    }
                }
            }
        }
    }
    #endif
    return c
}

private extension Data {
    func readUInt32(at offset: Int) -> UInt32 {
        var value: UInt32 = 0
        _ = Swift.withUnsafeMutableBytes(of: &value) { copyBytes(to: $0, from: (startIndex + offset)..<(startIndex + offset + 4)) }
        return UInt32(littleEndian: value)
    }
}
