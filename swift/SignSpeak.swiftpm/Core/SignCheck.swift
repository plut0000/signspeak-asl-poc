import Foundation

/// Lesson grading. A lesson already knows which sign it asked for, so it asks
/// "how likely is that sign?" rather than "what was signed?". The target only
/// has to be near the top of the model's 200 guesses. Same rules as the web
/// app's `src/lib/sign-check.ts`.
enum Verdict: Int, Comparable {
    case miss = 0, good, great
    static func < (a: Verdict, b: Verdict) -> Bool { a.rawValue < b.rawValue }
}

struct SignGrade {
    let target: String
    let verdict: Verdict
    /// Probability the model gave the target sign.
    let targetProb: Float
    /// 1 = the model's top guess.
    let rank: Int
    /// What the model thought it saw most.
    let guess: String
    let guessProb: Float

    func with(_ verdict: Verdict) -> SignGrade {
        SignGrade(target: target, verdict: verdict, targetProb: targetProb, rank: rank, guess: guess, guessProb: guessProb)
    }
}

enum CheckResult {
    case sign(SignGrade)
    case sentence([SignGrade], passed: Bool)
    /// Not the learner's fault: no heart lost.
    case unclear(String)
}

enum SignCheck {
    static let greatMinProb: Float = 0.35
    static let passMaxRank = 3
    static let passRankedMinProb: Float = 0.05
    static let passMinProb: Float = 0.12
    static let maxPieces = 24

    static func verdict(prob: Float, rank: Int) -> Verdict {
        if rank == 1 && prob >= greatMinProb { return .great }
        if prob >= passMinProb { return .good }
        if rank <= passMaxRank && prob >= passRankedMinProb { return .good }
        return .miss
    }

    static func grade(_ probs: [Float], target: String, labels: [String]) -> SignGrade {
        var best = 0
        for i in 1..<probs.count where probs[i] > probs[best] { best = i }
        guard let id = labels.firstIndex(of: target) else {
            return SignGrade(target: target, verdict: .miss, targetProb: 0, rank: probs.count, guess: labels[best], guessProb: probs[best])
        }
        let p = probs[id]
        let rank = 1 + probs.filter { $0 > p }.count
        return SignGrade(target: target, verdict: verdict(prob: p, rank: rank), targetProb: p, rank: rank, guess: labels[best], guessProb: probs[best])
    }

    static func best(_ grades: [SignGrade]) -> SignGrade? {
        var best: SignGrade?
        for g in grades {
            if let b = best, g.verdict < b.verdict || (g.verdict == b.verdict && g.targetProb <= b.targetProb) { continue }
            best = g
        }
        return best
    }

    /// Walk the pieces in order and find each target after the previous one.
    static func gradeSentence(_ pieces: [[Float]], targets: [String], labels: [String]) -> ([SignGrade], Bool) {
        var grades: [SignGrade] = []
        var cursor = 0
        for target in targets {
            var found: (SignGrade, Int)?
            if cursor < pieces.count {
                for i in cursor..<pieces.count {
                    let g = grade(pieces[i], target: target, labels: labels)
                    if g.verdict != .miss { found = (g, i); break }
                }
            }
            if let (g, i) = found {
                grades.append(g)
                cursor = i + 1
                continue
            }
            // Out of order or not there: show the closest read, as a miss.
            let fallback = best(pieces.map { grade($0, target: target, labels: labels) })
            grades.append(fallback?.with(.miss) ?? SignGrade(target: target, verdict: .miss, targetProb: 0, rank: labels.count, guess: "", guessProb: 0))
        }
        return (grades, grades.allSatisfy { $0.verdict != .miss })
    }

    /// The whole check for one take, on device. Mirrors `/api/check-sign`.
    static func check(_ clip: LandmarkClip, targets: [String], sentence: Bool, fps: Double?, model: SignModel) -> CheckResult {
        if clip.frames == 0 || clip.handFrames == 0 {
            return .unclear("We couldn't see your hands. Check your lighting and keep both hands in the frame.")
        }
        if clip.frames < Landmarks.minFrames {
            return .unclear("That was a bit quick. Sign again, nice and clear.")
        }
        if clip.handFrames < Landmarks.minHandFrames
            || Double(clip.handFrames) / Double(clip.frames) < Landmarks.minHandFrameRatio {
            return .unclear("We couldn't see your hands. Step back a little and keep them in the frame.")
        }
        let labels = model.labels
        var pieces: [[Float]] = []
        for s in Segmentation.segments(clip, fps: fps).prefix(maxPieces) {
            guard s.end - s.start >= Landmarks.minFrames, s.handFrames >= Landmarks.minHandFrames else { continue }
            pieces.append(model.probabilities(Preprocess.features(clip.slice(s.start, s.end))))
        }
        if !sentence {
            // Whole take plus each piece: idle time around the sign doesn't count against you.
            let whole = model.probabilities(Preprocess.features(clip))
            let grades = ([whole] + pieces).map { grade($0, target: targets[0], labels: labels) }
            return .sign(best(grades)!)
        }
        if pieces.isEmpty { pieces.append(model.probabilities(Preprocess.features(clip))) }
        let (grades, passed) = gradeSentence(pieces, targets: targets, labels: labels)
        return .sentence(grades, passed: passed)
    }
}
