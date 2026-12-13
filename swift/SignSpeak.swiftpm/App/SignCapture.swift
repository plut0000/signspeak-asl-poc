import SwiftUI

/// One camera check: count in, record until the hands drop, then grade the
/// take on device. Same timing as the web app's `use-sign-capture.ts`.
@MainActor
final class SignCapture: ObservableObject {
    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case recording
        case checking
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var elapsed: Double = 0

    static let countFrom = 3
    static let countStep: UInt64 = 750_000_000
    static let minHandsSeconds = 0.45

    private var task: Task<Void, Never>?
    private var stopRequested = false

    func limits(sentence: Bool) -> (max: Double, quiet: Double) {
        sentence ? (12, 1.6) : (5, 0.7)
    }

    /// Runs a full check and reports the result. Cancelling reports nothing.
    func run(tracker: CameraTracker, model: SignModel, targets: [String], sentence: Bool,
             countIn: Bool = true, done: @escaping (CheckResult) -> Void) {
        cancel(tracker: tracker)
        stopRequested = false
        task = Task { [weak self] in
            guard let self else { return }
            if countIn {
                for n in stride(from: Self.countFrom, through: 1, by: -1) {
                    self.phase = .countdown(n)
                    try? await Task.sleep(nanoseconds: Self.countStep)
                    if Task.isCancelled { return }
                }
            }
            self.phase = .recording
            tracker.beginRecording()
            let limit = self.limits(sentence: sentence)
            let started = Date()
            var handsSeconds = 0.0
            var lastHands = Date()
            var lastTick = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                let now = Date()
                if tracker.handCount > 0 {
                    handsSeconds += now.timeIntervalSince(lastTick)
                    lastHands = now
                }
                lastTick = now
                self.elapsed = now.timeIntervalSince(started)
                let quiet = now.timeIntervalSince(lastHands)
                if self.stopRequested || self.elapsed >= limit.max
                    || (handsSeconds >= Self.minHandsSeconds && quiet >= limit.quiet) {
                    break
                }
            }
            if Task.isCancelled { return }
            self.phase = .checking
            let clip: (LandmarkClip, Double?) = await withCheckedContinuation { cont in
                tracker.endRecording { clip, fps in cont.resume(returning: (clip, fps)) }
            }
            let result = await Task.detached(priority: .userInitiated) {
                SignCheck.check(clip.0, targets: targets, sentence: sentence, fps: clip.1, model: model)
            }.value
            if Task.isCancelled { return }
            self.phase = .idle
            self.elapsed = 0
            done(result)
        }
    }

    /// "I'm done": stop recording now and check what we have.
    func finishEarly() { stopRequested = true }

    func cancel(tracker: CameraTracker) {
        task?.cancel()
        task = nil
        if phase == .recording { tracker.cancelRecording() }
        phase = .idle
        elapsed = 0
    }
}
