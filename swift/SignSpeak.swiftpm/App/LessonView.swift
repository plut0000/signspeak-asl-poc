import SwiftUI
import UIKit

/// Plays one lesson: learn cards, camera checks, quizzes and a closing sentence,
/// with hearts, XP, a skip on every camera step, and confetti at the end.
struct LessonView: View {
    let lesson: Lesson
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var tracker = CameraTracker()
    @StateObject private var capture = SignCapture()

    @State private var index = 0
    @State private var hearts = Course.heartsPerLesson
    @State private var xp = 0
    @State private var misses = 0
    @State private var skips = 0
    @State private var retrying = false
    @State private var feedback: Feedback?
    @State private var quizChoice: String?
    @State private var finished = false
    @State private var outOfHearts = false
    @State private var confirmQuit = false
    @State private var heartShake = 0

    private var step: LessonStep { lesson.steps[min(index, lesson.steps.count - 1)] }
    private var usesCamera: Bool { lesson.steps.contains { $0.usesCamera } }
    /// No camera, no permission, or no model: camera steps become self-checked practice.
    private var practiceOnly: Bool {
        switch tracker.status {
        case .denied, .unavailable: return true
        default: return app.model == nil && app.modelError != nil
        }
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width > 700
            VStack(spacing: 0) {
                topBar
                content(wide: wide)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 20)
                bottomBar
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .overlay {
            if finished { DoneOverlay(lesson: lesson, xp: xp, stars: Progress.stars(misses: misses, skips: skips), close: close) }
            if outOfHearts { OutOfHeartsOverlay(restart: restart, close: close) }
        }
        .onAppear {
            if usesCamera && CameraTracker.hasCamera { tracker.start() }
        }
        .onDisappear {
            capture.cancel(tracker: tracker)
            tracker.stop()
        }
        .confirmationDialog("Quit this lesson?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit", role: .destructive, action: close)
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("You'll lose your progress in this lesson.")
        }
    }

    // MARK: Layout

    private var topBar: some View {
        HStack(spacing: 18) {
            Button { confirmQuit = true } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .background(Theme.fill, in: Circle())
            }
            .accessibilityLabel("Quit lesson")
            .keyboardShortcut(.cancelAction)
            StepTrack(count: lesson.steps.count, current: index)
            HeartRow(hearts: hearts)
                .modifier(Shake(amount: CGFloat(heartShake)))
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func content(wide: Bool) -> some View {
        if step.usesCamera {
            let layout = wide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 16))
            layout {
                StepPrompt(step: step, feedback: feedback, practiceOnly: practiceOnly)
                    .frame(maxWidth: wide ? 380 : .infinity, maxHeight: wide ? .infinity : nil, alignment: .topLeading)
                cameraPanel
            }
            .padding(.top, 8)
        } else {
            ScrollView {
                switch step {
                case .learn(let gloss):
                    LearnCard(sign: Course.sign(gloss))
                case .quiz(let gloss, let others):
                    QuizCard(sign: Course.sign(gloss), options: quizOptions(gloss, others),
                             choice: $quizChoice, locked: feedback != nil)
                default:
                    EmptyView()
                }
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: 600)
        }
    }

    private var cameraPanel: some View {
        ZStack {
            if practiceOnly {
                NoCameraCard(status: tracker.status, modelError: app.modelError)
            } else {
                CameraPreview(tracker: tracker)
                CameraStatusOverlay(tracker: tracker, capture: capture, step: step,
                                    warmupProgress: warmupProgress)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(borderColor, lineWidth: 3))
        .animation(.easeOut(duration: 0.2), value: feedback?.tone)
        .aspectRatio(3 / 4, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: index) { await watchWarmup() }
    }

    private var borderColor: Color {
        switch feedback?.tone {
        case .good: return Theme.success
        case .bad: return Theme.danger
        case .neutral: return Theme.streak
        case nil: return capture.phase == .recording ? Theme.danger : .clear
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let feedback {
            FeedbackSheet(feedback: feedback,
                          primary: { feedbackPrimary(feedback) },
                          secondary: { skipStep(countAsSkip: !feedback.alreadyCounted) })
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            actionBar
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            if step.usesCamera && !practiceOnly {
                Button { skipStep(countAsSkip: step != .warmup) } label: { ActionLabel(title: skipTitle) }
                    .secondaryAction()
                    .frame(maxWidth: 240)
                    .disabled(capture.phase == .checking)
            }
            primaryButton
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private var skipTitle: String {
        step == .warmup ? "Skip warm-up" : "Skip this sign"
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch step {
        case .learn:
            Button(action: advance) { ActionLabel(title: "Continue") }
                .primaryAction().keyboardShortcut(.defaultAction)
        case .quiz:
            Button(action: checkQuiz) { ActionLabel(title: "Check answer") }
                .primaryAction().disabled(quizChoice == nil).keyboardShortcut(.defaultAction)
        case .warmup:
            Button(action: advance) { ActionLabel(title: practiceOnly ? "Continue" : "Show both hands to continue") }
                .primaryAction().disabled(!practiceOnly)
        case .sign, .sentence:
            if practiceOnly {
                Button(action: selfChecked) { ActionLabel(title: "I signed it") }
                    .primaryAction().keyboardShortcut(.defaultAction)
            } else {
                switch capture.phase {
                case .idle:
                    Button(action: startCheck) { ActionLabel(title: app.model == nil ? "Loading the sign model…" : "Start signing") }
                        .primaryAction()
                        .disabled(app.model == nil || tracker.status != .running)
                        .keyboardShortcut(.defaultAction)
                case .countdown:
                    Button { capture.cancel(tracker: tracker) } label: { ActionLabel(title: "Cancel") }
                        .secondaryAction()
                case .recording:
                    Button(action: capture.finishEarly) { ActionLabel(title: "Done signing") }
                        .primaryAction(Theme.danger)
                        .keyboardShortcut(.defaultAction)
                case .checking:
                    Button {} label: { ActionLabel(title: "Checking…") }
                        .primaryAction().disabled(true)
                }
            }
        }
    }

    // MARK: Steps

    private func quizOptions(_ gloss: String, _ others: [String]) -> [SignInfo] {
        // Stable shuffle per step, so options don't jump around on redraw.
        var options = ([gloss] + others).map(Course.sign)
        let seed = lesson.id.unicodeScalars.reduce(index) { $0 &* 31 &+ Int($1.value) }
        options.sort { ($0.gloss.hashValueStable ^ seed) < ($1.gloss.hashValueStable ^ seed) }
        return options
    }

    @State private var warmupProgress: Double = 0

    private func watchWarmup() async {
        warmupProgress = 0
        guard step == .warmup else { return }
        var held = 0.0
        while !Task.isCancelled && step == .warmup && feedback == nil {
            try? await Task.sleep(nanoseconds: 100_000_000)
            held = tracker.handCount >= 2 && tracker.bodyInFrame ? held + 0.1 : max(0, held - 0.2)
            warmupProgress = min(1, held / 1.2)
            if held >= 1.2 {
                Haptics.success()
                withAnimation(.spring) {
                    feedback = Feedback(tone: .good, title: "Both hands in view", detail: "Keep this distance for the whole lesson.", primaryTitle: "Continue")
                }
                return
            }
        }
    }

    private func startCheck() {
        guard let model = app.model else { return }
        let targets: [String]
        let sentence: Bool
        switch step {
        case .sign(let gloss, _):
            targets = [gloss]
            sentence = false
        case .sentence(let glosses, _):
            targets = glosses
            sentence = true
        default:
            return
        }
        capture.run(tracker: tracker, model: model, targets: targets, sentence: sentence) { result in
            handle(result)
        }
    }

    private func handle(_ result: CheckResult) {
        switch result {
        case .unclear(let message):
            Haptics.warning()
            show(Feedback(tone: .neutral, title: "Couldn't read that take", detail: message + " You didn't lose a heart.",
                          primaryTitle: "Try again", secondaryTitle: "Skip", retry: true))
        case .sign(let grade):
            if grade.verdict == .miss { missed(detail: missDetail(grade)) } else { passed(grades: [grade], great: grade.verdict == .great) }
        case .sentence(let grades, let ok):
            if ok {
                passed(grades: grades, great: grades.allSatisfy { $0.verdict == .great })
            } else {
                let firstMiss = grades.first { $0.verdict == .miss }
                let word = firstMiss.map { Course.sign($0.target).word } ?? "one sign"
                missed(detail: "\(word.uppercased()) didn't come through. Sign the whole sentence again, in order.", grades: grades)
            }
        }
    }

    private func missDetail(_ grade: SignGrade) -> String {
        let looked = Course.signs[grade.guess].map { "It looked more like \($0.word.uppercased()). " } ?? ""
        return looked + "Reread how to make it, then try again with slower, bigger movements."
    }

    private func passed(grades: [SignGrade], great: Bool) {
        let earned = retrying ? step.xp / 2 : step.xp
        xp += earned
        Haptics.success()
        let title: String
        if case .sentence(let glosses, _) = step {
            title = "You signed all \(glosses.count) in order"
        } else {
            title = great ? "Clear and correct" : "Correct"
        }
        show(Feedback(tone: .good, title: title,
                      detail: retrying ? "+\(earned) XP. A retry earns half." : "+\(earned) XP",
                      primaryTitle: "Continue", grades: grades))
    }

    private func missed(detail: String, grades: [SignGrade] = []) {
        misses += 1
        loseHeart()
        guard hearts > 0 else { return }
        show(Feedback(tone: .bad, title: "Not quite", detail: detail, primaryTitle: "Try again",
                      secondaryTitle: "Skip", grades: grades, retry: true, alreadyCounted: true))
    }

    private func selfChecked() {
        xp += step.xp
        show(Feedback(tone: .good, title: "Practiced", detail: "+\(step.xp) XP. Without a camera, this sign wasn't checked.", primaryTitle: "Continue"))
    }

    private func checkQuiz() {
        guard case .quiz(let gloss, _) = step, let choice = quizChoice else { return }
        if choice == gloss {
            xp += step.xp
            Haptics.success()
            show(Feedback(tone: .good, title: "Correct", detail: "+\(step.xp) XP", primaryTitle: "Continue"))
        } else {
            misses += 1
            loseHeart()
            guard hearts > 0 else { return }
            show(Feedback(tone: .bad, title: "Not quite",
                          detail: "That description is \(Course.sign(gloss).word.uppercased()).", primaryTitle: "Continue"))
        }
    }

    private func loseHeart() {
        hearts -= 1
        Haptics.error()
        withAnimation(.default) { heartShake += 1 }
        if hearts <= 0 {
            capture.cancel(tracker: tracker)
            withAnimation(.spring) { outOfHearts = true }
        }
    }

    private func show(_ value: Feedback) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { feedback = value }
    }

    private func feedbackPrimary(_ value: Feedback) {
        if value.retry {
            // Half XP only after a real miss; an unclear take wasn't the learner's fault.
            if value.alreadyCounted { retrying = true }
            withAnimation { feedback = nil }
            if step.usesCamera && !practiceOnly { startCheck() }
        } else {
            advance()
        }
    }

    private func skipStep(countAsSkip: Bool) {
        capture.cancel(tracker: tracker)
        if countAsSkip { skips += 1 }
        advance()
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.2)) {
            feedback = nil
            quizChoice = nil
            retrying = false
            if index + 1 >= lesson.steps.count {
                index = lesson.steps.count
                finished = true
                app.finish(lesson, xp: xp, stars: Progress.stars(misses: misses, skips: skips))
                tracker.stop()
            } else {
                index += 1
            }
        }
    }

    private func restart() {
        capture.cancel(tracker: tracker)
        index = 0; hearts = Course.heartsPerLesson; xp = 0; misses = 0; skips = 0
        retrying = false; feedback = nil; quizChoice = nil; finished = false
        withAnimation { outOfHearts = false }
    }

    private func close() {
        capture.cancel(tracker: tracker)
        tracker.stop()
        app.openLesson = nil
        dismiss()
    }
}

/// What the bottom sheet says after a check.
struct Feedback {
    enum Tone: Equatable { case good, bad, neutral }
    var tone: Tone
    var title: String
    var detail: String
    var primaryTitle: String
    var secondaryTitle: String? = nil
    var grades: [SignGrade] = []
    /// The primary action re-runs the same step.
    var retry = false
    /// A miss was already counted, so skipping now doesn't count again.
    var alreadyCounted = false
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 4), y: 0))
    }
}

extension String {
    /// Deterministic across launches (Swift's hashValue is randomly seeded).
    var hashValueStable: Int {
        unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
    }
}

/// One segment per step, so the length of the lesson is visible up front.
struct StepTrack: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i < current ? Theme.accent : i == current ? Theme.accent.opacity(0.35) : Theme.fill)
                    .frame(height: 6)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(min(current + 1, count)) of \(count)")
    }
}

struct HeartRow: View {
    let hearts: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<Course.heartsPerLesson, id: \.self) { i in
                Image(systemName: i < hearts ? "heart.fill" : "heart")
                    .foregroundStyle(i < hearts ? Theme.danger : Color.secondary.opacity(0.4))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .font(.system(size: 17, weight: .semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hearts == 1 ? "1 heart left" : "\(hearts) hearts left")
    }
}
