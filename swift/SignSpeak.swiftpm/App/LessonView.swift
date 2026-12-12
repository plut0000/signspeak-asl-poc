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
        .background(Theme.background.ignoresSafeArea())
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
        HStack(spacing: 16) {
            Button { confirmQuit = true } label: {
                Image(systemName: "xmark").font(.title3.weight(.bold)).foregroundStyle(Theme.muted)
            }
            .accessibilityLabel("Quit lesson")
            .keyboardShortcut(.cancelAction)
            ProgressView(value: Double(index), total: Double(lesson.steps.count))
                .tint(Theme.success)
                .scaleEffect(x: 1, y: 2.4)
                .accessibilityLabel("Step \(index + 1) of \(lesson.steps.count)")
            HStack(spacing: 4) {
                Image(systemName: "heart.fill").foregroundStyle(Theme.danger)
                Text("\(hearts)").font(.headline.weight(.heavy).monospacedDigit())
            }
            .modifier(Shake(amount: CGFloat(heartShake)))
            .accessibilityLabel("\(hearts) hearts left")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func content(wide: Bool) -> some View {
        if step.usesCamera {
            let layout = wide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 16))
            layout {
                StepPrompt(step: step, feedback: feedback, practiceOnly: practiceOnly)
                    .frame(maxWidth: wide ? 360 : .infinity, maxHeight: wide ? .infinity : nil)
                cameraPanel
            }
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
            .frame(maxWidth: 620)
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
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(borderColor, lineWidth: 4))
        .aspectRatio(3 / 4, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: index) { await watchWarmup() }
    }

    private var borderColor: Color {
        switch feedback?.tone {
        case .good: return Theme.success
        case .bad: return Theme.danger
        case .neutral: return Theme.gold
        case nil: return capture.phase == .recording ? Theme.danger : Theme.line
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
        HStack(spacing: 14) {
            if step.usesCamera && !practiceOnly {
                Button(skipTitle) { skipStep(countAsSkip: step != .warmup) }
                    .buttonStyle(.chunkyQuiet)
                    .frame(maxWidth: 220)
                    .disabled(capture.phase == .checking)
            }
            primaryButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private var skipTitle: String {
        step == .warmup ? "Skip warm-up" : "Can't sign now"
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch step {
        case .learn:
            Button("Got it", action: advance).buttonStyle(.chunky).keyboardShortcut(.defaultAction)
        case .quiz:
            Button("Check", action: checkQuiz).buttonStyle(.chunky)
                .disabled(quizChoice == nil).keyboardShortcut(.defaultAction)
        case .warmup:
            Button(practiceOnly ? "Continue" : "Waiting for both hands…", action: advance)
                .buttonStyle(.chunky).disabled(!practiceOnly)
        case .sign, .sentence:
            if practiceOnly {
                Button("I signed it", action: selfChecked).buttonStyle(.chunky).keyboardShortcut(.defaultAction)
            } else {
                switch capture.phase {
                case .idle:
                    Button(app.model == nil ? "Loading the sign model…" : "Check my sign", action: startCheck)
                        .buttonStyle(.chunky)
                        .disabled(app.model == nil || tracker.status != .running)
                        .keyboardShortcut(.defaultAction)
                case .countdown:
                    Button("Cancel") { capture.cancel(tracker: tracker) }.buttonStyle(.chunkyQuiet)
                case .recording:
                    Button("I'm done", action: capture.finishEarly).buttonStyle(.chunky(Theme.danger, text: .white))
                        .keyboardShortcut(.defaultAction)
                case .checking:
                    Button("Checking…") {}.buttonStyle(.chunky).disabled(true)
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
                    feedback = Feedback(tone: .good, title: "You're all set!", detail: "We can see both hands. Let's learn some signs.", primaryTitle: "Let's go")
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
            show(Feedback(tone: .neutral, title: "Hmm, we couldn't tell", detail: message + " No heart lost.",
                          primaryTitle: "Try again", secondaryTitle: "Skip", retry: true))
        case .sign(let grade):
            if grade.verdict == .miss { missed(detail: missDetail(grade)) } else { passed(grades: [grade], great: grade.verdict == .great) }
        case .sentence(let grades, let ok):
            if ok {
                passed(grades: grades, great: grades.allSatisfy { $0.verdict == .great })
            } else {
                let firstMiss = grades.first { $0.verdict == .miss }
                let word = firstMiss.map { Course.sign($0.target).word } ?? "one sign"
                missed(detail: "Check \"\(word)\", then sign the whole sentence again, in order.", grades: grades)
            }
        }
    }

    private func missDetail(_ grade: SignGrade) -> String {
        let looked = Course.signs[grade.guess].map { "It looked more like \"\($0.word)\". " } ?? ""
        return looked + "Check the tips and try again. Big, clear movements help."
    }

    private func passed(grades: [SignGrade], great: Bool) {
        let earned = retrying ? step.xp / 2 : step.xp
        xp += earned
        Haptics.success()
        show(Feedback(tone: .good, title: great ? ["Nailed it!", "Beautiful!", "Perfect!"].randomElement()! : "Nice, that works!",
                      detail: retrying ? "+\(earned) XP (half XP on a retry)" : "+\(earned) XP",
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
        show(Feedback(tone: .good, title: "Nice practice!", detail: "Not checked without a camera. +\(step.xp) XP", primaryTitle: "Continue"))
    }

    private func checkQuiz() {
        guard case .quiz(let gloss, _) = step, let choice = quizChoice else { return }
        if choice == gloss {
            xp += step.xp
            Haptics.success()
            show(Feedback(tone: .good, title: "Correct!", detail: "+\(step.xp) XP", primaryTitle: "Continue"))
        } else {
            misses += 1
            loseHeart()
            guard hearts > 0 else { return }
            show(Feedback(tone: .bad, title: "Not this time",
                          detail: "That one was \"\(Course.sign(gloss).word)\".", primaryTitle: "Continue"))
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
    enum Tone { case good, bad, neutral }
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
