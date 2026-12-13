import Foundation

/// The landmark layout the sign model was trained on (ASL Citizen keypoints,
/// MediaPipe Holistic style): 33 pose joints, then the left hand (21), then the
/// right hand (21), each as x, y, z in normalized image coordinates with the
/// origin at the top left. A missing hand is all zeros.
enum Landmarks {
    static let poseJoints = 33
    static let handJoints = 21
    static let joints = 75
    static let coords = 3
    static let posDim = joints * coords          // 225
    static let featDim = posDim * 2              // 450 (positions + velocities)
    static let targetLength = 200
    static let leftShoulder = 11
    static let rightShoulder = 12
    static let leftWrist = 15
    static let rightWrist = 16
    static let leftHandOffset = poseJoints                // 33
    static let rightHandOffset = poseJoints + handJoints  // 54

    /// Quality gates, same as the web app.
    static let minFrames = 8
    static let minHandFrames = 4
    static let minHandFrameRatio = 0.2
    static let maxFrames = 900
}

/// One camera frame packed into the model layout (225 floats).
struct LandmarkFrame {
    var values = [Float](repeating: 0, count: Landmarks.posDim)

    var hasLeftHand: Bool { anyNonZero(from: Landmarks.leftHandOffset) }
    var hasRightHand: Bool { anyNonZero(from: Landmarks.rightHandOffset) }
    var hasHand: Bool { hasLeftHand || hasRightHand }

    private func anyNonZero(from joint: Int) -> Bool {
        let start = joint * Landmarks.coords
        for i in start..<(start + Landmarks.handJoints * Landmarks.coords) where values[i] != 0 {
            return true
        }
        return false
    }
}

/// A recorded take: frames × 225 floats, back to back.
struct LandmarkClip {
    private(set) var packed: [Float] = []
    private(set) var frames = 0
    private(set) var handFrames = 0

    init() {}

    init(packed: [Float], frames: Int) {
        precondition(packed.count >= frames * Landmarks.posDim)
        self.packed = Array(packed.prefix(frames * Landmarks.posDim))
        self.frames = frames
        for t in 0..<frames where frameHasHand(t) { handFrames += 1 }
    }

    mutating func append(_ frame: LandmarkFrame) {
        guard frames < Landmarks.maxFrames else { return }
        packed.append(contentsOf: frame.values)
        frames += 1
        if frame.hasHand { handFrames += 1 }
    }

    func slice(_ start: Int, _ end: Int) -> LandmarkClip {
        LandmarkClip(packed: Array(packed[(start * Landmarks.posDim)..<(end * Landmarks.posDim)]), frames: end - start)
    }

    private func frameHasHand(_ t: Int) -> Bool {
        let base = t * Landmarks.posDim + Landmarks.leftHandOffset * Landmarks.coords
        for i in base..<((t + 1) * Landmarks.posDim) where packed[i] != 0 { return true }
        return false
    }
}
