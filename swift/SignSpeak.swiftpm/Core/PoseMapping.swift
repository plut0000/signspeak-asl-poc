import Foundation

/// Packs Apple Vision's body and hand points into the MediaPipe layout the
/// model was trained on. Pure math, so the Linux checks can run it.
///
/// Differences from MediaPipe, and how they're handled:
/// - Vision's origin is bottom-left; MediaPipe's is top-left. Callers pass
///   points already flipped to top-left (see `ImagePoint`).
/// - Vision has 19 body joints, MediaPipe 33. Joints Vision lacks (inner/outer
///   eyes, mouth, finger joints on the pose, heels, toes) are estimated from
///   neighbours, and legs below the frame are extended from the torso, the way
///   MediaPipe guesses off-screen joints. Zeros would look like a broken pose.
/// - Vision gives no depth, so z is 0 everywhere.
/// - Units: x and y are pixels divided by a 4:3 landscape frame's width and
///   height, so a portrait iPad camera has the same x:y scale as the 640×480
///   webcam the web app uses.
struct ImagePoint { var x: Double; var y: Double }

enum PoseMapping {
    /// MediaPipe pose indices, filled from Vision joints by the caller.
    static let nose = 0, leftEye = 2, rightEye = 5, leftEar = 7, rightEar = 8
    static let leftShoulder = 11, rightShoulder = 12, leftElbow = 13, rightElbow = 14
    static let leftWrist = 15, rightWrist = 16, leftHip = 23, rightHip = 24
    static let leftKnee = 25, rightKnee = 26, leftAnkle = 27, rightAnkle = 28

    /// Which model hand slot holds the signer's right hand. The web app fills
    /// the slots from MediaPipe's handedness label on an un-mirrored camera
    /// frame; MediaPipe assumes a mirrored selfie, so its "Left" is the
    /// signer's right hand and lands in the first (left) slot. Flip this if
    /// tests on a real device read better the other way (see swift/README.md).
    static let rightHandGoesInFirstSlot = true

    struct Hand {
        /// 21 points in MediaPipe hand order (wrist, thumb 1–4, index 5–8, middle, ring, little).
        var points: [ImagePoint?]
        /// Vision's guess: true = signer's right hand, false = left, nil = unknown.
        var isRight: Bool?
    }

    /// Returns nil without both shoulders: the model normalizes on them.
    static func frame(pose known: [Int: ImagePoint], hands: [Hand]) -> LandmarkFrame? {
        guard let ls = known[leftShoulder], let rs = known[rightShoulder] else { return nil }
        var p = [ImagePoint?](repeating: nil, count: Landmarks.poseJoints)
        for (i, pt) in known where i < Landmarks.poseJoints { p[i] = pt }
        let width = max(hypot(ls.x - rs.x, ls.y - rs.y), 1e-3)
        let mid = ImagePoint(x: (ls.x + rs.x) / 2, y: (ls.y + rs.y) / 2)
        func add(_ a: ImagePoint, _ dx: Double, _ dy: Double) -> ImagePoint { ImagePoint(x: a.x + dx, y: a.y + dy) }
        func lerp(_ a: ImagePoint, _ b: ImagePoint, _ t: Double) -> ImagePoint { ImagePoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }

        // Head.
        let noseGuess = p[nose] ?? add(mid, 0, -0.75 * width)
        p[nose] = noseGuess
        if p[leftEye] == nil { p[leftEye] = add(noseGuess, (ls.x - rs.x) * 0.12, -0.12 * width) }
        if p[rightEye] == nil { p[rightEye] = add(noseGuess, (rs.x - ls.x) * 0.12, -0.12 * width) }
        let le = p[leftEye]!, re = p[rightEye]!
        p[1] = lerp(re, le, 0.65)  // left eye inner
        p[3] = lerp(re, le, 1.35)  // left eye outer
        p[4] = lerp(le, re, 0.65)  // right eye inner
        p[6] = lerp(le, re, 1.35)  // right eye outer
        if p[leftEar] == nil { p[leftEar] = lerp(re, le, 2.2) }
        if p[rightEar] == nil { p[rightEar] = lerp(le, re, 2.2) }
        let eyeMid = lerp(le, re, 0.5)
        let down = ImagePoint(x: noseGuess.x - eyeMid.x, y: noseGuess.y - eyeMid.y)
        let mouth = add(noseGuess, down.x * 0.9, down.y * 0.9)
        p[9] = add(mouth, (ls.x - rs.x) * 0.1, 0)   // mouth left
        p[10] = add(mouth, (rs.x - ls.x) * 0.1, 0)  // mouth right

        // Arms: a missing elbow or wrist hangs below the shoulder.
        if p[leftElbow] == nil { p[leftElbow] = add(ls, 0, 0.9 * width) }
        if p[rightElbow] == nil { p[rightElbow] = add(rs, 0, 0.9 * width) }

        // Hands: put each in a slot by the pose wrist it's closest to.
        var slots: [Int: [ImagePoint?]] = [:]
        var assigned: [(hand: Hand, right: Bool)] = []
        for hand in hands.prefix(2) {
            guard let wrist = hand.points.first ?? nil else { continue }
            var right: Bool
            if let lw = p[leftWrist], let rw = p[rightWrist] {
                right = hypot(wrist.x - rw.x, wrist.y - rw.y) < hypot(wrist.x - lw.x, wrist.y - lw.y)
            } else if let isRight = hand.isRight {
                right = isRight
            } else {
                // Un-mirrored camera: the signer's right hand is on the image's left.
                right = wrist.x < mid.x
            }
            if assigned.count == 1 && assigned[0].right == right {
                // Two hands claimed the same side: the one further toward that side keeps it.
                let other = assigned[0].hand.points[0]!
                let thisIsOuter = right ? wrist.x < other.x : wrist.x > other.x
                if thisIsOuter { assigned[0].right.toggle() } else { right.toggle() }
            }
            assigned.append((hand, right))
        }
        for (hand, right) in assigned {
            let slot = right == rightHandGoesInFirstSlot ? Landmarks.leftHandOffset : Landmarks.rightHandOffset
            slots[slot] = hand.points
            // The pose has its own wrist, pinky, index and thumb points: take them from the hand.
            let base = right ? rightWrist : leftWrist
            if p[base] == nil { p[base] = hand.points[0] }
            p[base + 2] = hand.points[17] ?? p[base]   // pinky
            p[base + 4] = hand.points[5] ?? p[base]    // index
            p[base + 6] = hand.points[2] ?? p[base]    // thumb
        }
        if p[leftWrist] == nil { p[leftWrist] = add(p[leftElbow]!, 0, 0.8 * width) }
        if p[rightWrist] == nil { p[rightWrist] = add(p[rightElbow]!, 0, 0.8 * width) }
        for base in [leftWrist, rightWrist] {
            for k in [2, 4, 6] where p[base + k] == nil {
                p[base + k] = add(p[base]!, 0, 0.12 * width)
            }
        }

        // Hips and legs, usually below the frame when signing.
        if p[leftHip] == nil { p[leftHip] = add(ls, (rs.x - ls.x) * 0.2, 1.6 * width) }
        if p[rightHip] == nil { p[rightHip] = add(rs, (ls.x - rs.x) * 0.2, 1.6 * width) }
        let torsoL = p[leftHip]!.y - ls.y, torsoR = p[rightHip]!.y - rs.y
        if p[leftKnee] == nil { p[leftKnee] = add(p[leftHip]!, 0, torsoL * 0.95) }
        if p[rightKnee] == nil { p[rightKnee] = add(p[rightHip]!, 0, torsoR * 0.95) }
        if p[leftAnkle] == nil { p[leftAnkle] = add(p[leftKnee]!, 0, torsoL * 0.95) }
        if p[rightAnkle] == nil { p[rightAnkle] = add(p[rightKnee]!, 0, torsoR * 0.95) }
        p[29] = add(p[leftAnkle]!, 0, 0.08 * width)    // heels
        p[30] = add(p[rightAnkle]!, 0, 0.08 * width)
        p[31] = add(p[leftAnkle]!, (ls.x - rs.x) * 0.1, 0.12 * width)  // toes
        p[32] = add(p[rightAnkle]!, (rs.x - ls.x) * 0.1, 0.12 * width)

        var frame = LandmarkFrame()
        for (i, pt) in p.enumerated() {
            guard let pt else { continue }
            frame.values[i * 3] = Float(pt.x)
            frame.values[i * 3 + 1] = Float(pt.y)
        }
        for (slot, points) in slots {
            let wrist = points.first ?? nil
            for (j, maybe) in points.prefix(Landmarks.handJoints).enumerated() {
                // A joint Vision missed sits on the wrist rather than at 0, 0.
                guard let pt = maybe ?? wrist else { continue }
                frame.values[(slot + j) * 3] = Float(pt.x)
                frame.values[(slot + j) * 3 + 1] = Float(pt.y)
            }
        }
        return frame
    }
}
