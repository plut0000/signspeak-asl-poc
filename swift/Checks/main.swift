import Foundation

// Compares the Swift port with the web app's pipeline on the clips in
// fixtures.json (made by tools/make-fixtures.ts with onnxruntime), then checks
// the course and progress rules.

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let resources = here.deletingLastPathComponent().appendingPathComponent("SignSpeak.swiftpm/Resources")
var failures = 0
func check(_ ok: Bool, _ message: @autoclosure () -> String) {
    if !ok { failures += 1; print("FAIL:", message()) }
}

struct Fixture: Decodable {
    struct Grade: Decodable { let target: String; let verdict: String; let targetProb: Float; let rank: Int; let guess: String }
    let name: String, mode: String, targets: [String]
    let fps: Double, frames: Int, handFrames: Int
    let packed: [Float]
    let featureAbsSum: Double
    let featureHead: [Float]
    let segments: [[Int]]
    let wholeProbs: [Float]
    let pieceProbs: [[Float]]
    let grades: [Grade]
    let passed: Bool
}
struct Fixtures: Decodable { let cases: [Fixture] }

let model = try SignModel(weights: Data(contentsOf: resources.appendingPathComponent("bilstm200.bin")),
                          labels: Data(contentsOf: resources.appendingPathComponent("labels.json")))
let fixtures = try JSONDecoder().decode(Fixtures.self, from: Data(contentsOf: here.appendingPathComponent("fixtures.json")))

func maxDiff(_ a: [Float], _ b: [Float]) -> Float {
    zip(a, b).map { abs($0 - $1) }.max() ?? .infinity
}

var worstProb: Float = 0
let started = Date()
var inferences = 0
for f in fixtures.cases {
    let clip = LandmarkClip(packed: f.packed, frames: f.frames)
    check(clip.handFrames == f.handFrames, "\(f.name): hand frames \(clip.handFrames) vs \(f.handFrames)")

    let features = Preprocess.features(clip)
    let absSum = features.reduce(0.0) { $0 + Double(abs($1)) }
    check(abs(absSum - f.featureAbsSum) / f.featureAbsSum < 1e-4, "\(f.name): feature sum \(absSum) vs \(f.featureAbsSum)")
    check(maxDiff(Array(features[225..<241]), f.featureHead) < 1e-4, "\(f.name): velocity features differ")

    let segs = Segmentation.segments(clip, fps: f.fps).map { [$0.start, $0.end, $0.handFrames] }
    check(segs == f.segments, "\(f.name): segments \(segs) vs \(f.segments)")

    let whole = model.probabilities(features)
    inferences += 1
    worstProb = max(worstProb, maxDiff(whole, f.wholeProbs))
    var pieces: [[Float]] = []
    for s in Segmentation.segments(clip, fps: f.fps) where s.end - s.start >= 8 && s.handFrames >= 4 {
        pieces.append(model.probabilities(Preprocess.features(clip.slice(s.start, s.end))))
        inferences += 1
    }
    check(pieces.count == f.pieceProbs.count, "\(f.name): \(pieces.count) pieces vs \(f.pieceProbs.count)")
    for (a, b) in zip(pieces, f.pieceProbs) { worstProb = max(worstProb, maxDiff(a, b)) }

    let result = SignCheck.check(clip, targets: f.targets, sentence: f.mode == "sentence", fps: f.fps, model: model)
    inferences += pieces.count + (f.mode == "sign" ? 1 : 0)
    let grades: [SignGrade], passed: Bool
    switch result {
    case .sign(let g): grades = [g]; passed = g.verdict != .miss
    case .sentence(let g, let p): grades = g; passed = p
    case .unclear(let why): grades = []; passed = false; check(false, "\(f.name): unclear \(why)")
    }
    check(passed == f.passed, "\(f.name): passed \(passed) vs \(f.passed)")
    for (g, e) in zip(grades, f.grades) {
        check(g.target == e.target && "\(g.verdict)" == e.verdict && g.rank == e.rank && g.guess == e.guess,
              "\(f.name): grade \(g) vs \(e)")
        check(abs(g.targetProb - e.targetProb) < 1e-3, "\(f.name): target prob \(g.targetProb) vs \(e.targetProb)")
    }
    print("ok  \(f.name): \(grades.map { "\($0.target) \($0.verdict) \(String(format: "%.3f", $0.targetProb))" }.joined(separator: ", "))")
}
check(worstProb < 1e-4, "probabilities differ from onnxruntime by \(worstProb)")
print(String(format: "max |prob diff| vs onnxruntime: %.2e over %d inferences, %.0f ms each (this machine, no Accelerate)",
             worstProb, inferences, Date().timeIntervalSince(started) * 1000 / Double(inferences)))

// Unclear takes cost no heart.
switch SignCheck.check(LandmarkClip(), targets: ["HELLO"], sentence: false, fps: nil, model: model) {
case .unclear: break
default: check(false, "an empty take should be unclear")
}

// Course: every checked sign is one the model knows, every sign has a card.
for (gloss, info) in Course.signs {
    check(model.index(of: gloss) != nil, "\(gloss) is not one of the model's 200 signs")
    check(info.gloss == gloss, "\(gloss) card has the wrong gloss")
}
var ids = Set<String>()
for lesson in Course.allLessons {
    check(ids.insert(lesson.id).inserted, "duplicate lesson \(lesson.id)")
    for step in lesson.steps {
        let used: [String]
        switch step {
        case .warmup: used = []
        case .learn(let s), .sign(let s, _): used = [s]
        case .quiz(let s, let others): used = [s] + others; check(Set(used).count == used.count, "\(lesson.id) quiz repeats")
        case .sentence(let s, _): used = s
        }
        for g in used { check(Course.signs[g] != nil, "\(lesson.id) uses \(g) with no card") }
    }
    if case .sentence = lesson.steps.last {} else { check(false, "\(lesson.id) should end with a sentence") }
}
let first = Course.allLessons[0]
check(first.steps.first == .warmup, "the first lesson starts with the warm-up")
check(first.minutes <= 3, "the first lesson should take about 3 minutes")
check(Course.nextLessonId(after: first.id) == Course.allLessons[1].id, "next lesson follows course order")

// Progress and streaks.
check(Progress.previousDay("2027-03-01") == "2027-02-28", "previous day across a month")
check(Progress.previousDay("2028-01-01") == "2027-12-31", "previous day across a year")
var p = Progress()
check(p.currentLessonId == "hi-1" && p.unlocked("hi-1") && !p.unlocked("hi-2"), "only the first lesson is open")
p = p.completing(lesson: "hi-1", xp: 60, stars: 2, today: "2027-02-28")
check(p.streakCount == 1 && p.xp == 60 && p.unlocked("hi-2"), "first lesson starts a streak")
p = p.completing(lesson: "hi-1", xp: 30, stars: 3, today: "2027-02-28")
check(p.streakCount == 1 && p.completed["hi-1"] == 3, "same day keeps the streak, best stars kept")
p = p.completing(lesson: "hi-2", xp: 10, stars: 1, today: "2027-03-01")
check(p.streakCount == 2 && p.liveStreak(today: "2027-03-02") == 2 && p.liveStreak(today: "2027-03-03") == 0, "streak math")
check(Progress.stars(misses: 0, skips: 0) == 3 && Progress.stars(misses: 0, skips: 1) == 2 && Progress.stars(misses: 2, skips: 0) == 1, "stars")
let encoded = try JSONEncoder().encode(p)
check(try JSONDecoder().decode(Progress.self, from: encoded) == p, "progress round-trips")

// Vision → model layout.
do {
    func pt(_ x: Double, _ y: Double) -> ImagePoint { ImagePoint(x: x, y: y) }
    // Un-mirrored frame: the signer's left shoulder is on the image's right.
    let pose: [Int: ImagePoint] = [11: pt(0.6, 0.5), 12: pt(0.4, 0.5), 15: pt(0.7, 0.4), 16: pt(0.3, 0.4)]
    func hand(at x: Double, isRight: Bool?) -> PoseMapping.Hand {
        var points: [ImagePoint?] = (0..<21).map { pt(x + 0.005 * Double($0), 0.38) }
        points[8] = nil
        return PoseMapping.Hand(points: points, isRight: isRight)
    }
    // Vision's chirality is deliberately wrong here: the pose wrists decide.
    let frame = PoseMapping.frame(pose: pose, hands: [hand(at: 0.3, isRight: false), hand(at: 0.7, isRight: nil)])!
    let first = Landmarks.leftHandOffset * 3, second = Landmarks.rightHandOffset * 3
    check(abs(frame.values[first] - 0.3) < 1e-6, "the signer's right hand goes in the first hand slot, like the web app")
    check(abs(frame.values[second] - 0.7) < 1e-6, "the signer's left hand goes in the second slot")
    check(frame.values[first + 8 * 3] == frame.values[first], "a missed hand joint sits on the wrist")
    for j in 0..<Landmarks.poseJoints {
        check(frame.values[j * 3] != 0 || frame.values[j * 3 + 1] != 0, "pose joint \(j) is filled in")
    }
    check(PoseMapping.frame(pose: [11: pt(0.6, 0.5)], hands: []) == nil, "no frame without both shoulders")
    // Without pose wrists, two hands that claim the same side are split by position.
    let noWrists = PoseMapping.frame(pose: [11: pt(0.6, 0.5), 12: pt(0.4, 0.5)],
                                     hands: [hand(at: 0.65, isRight: true), hand(at: 0.35, isRight: true)])!
    check(abs(noWrists.values[first] - 0.35) < 1e-6 && abs(noWrists.values[second] - 0.65) < 1e-6, "same-side hands are split by position")
    // A whole take through the mapping still reads as hands to the model's gates.
    var clip = LandmarkClip()
    for _ in 0..<12 { clip.append(frame) }
    check(clip.frames == 12 && clip.handFrames == 12, "mapped frames count as hand frames")
}

if failures > 0 { print("\(failures) check(s) failed"); exit(1) }
print("all core checks passed")
