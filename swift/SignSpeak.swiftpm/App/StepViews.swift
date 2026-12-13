import SwiftUI

/// The column next to the camera: the sign to make, and how.
struct StepPrompt: View {
    let step: LessonStep
    let feedback: Feedback?
    let practiceOnly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch step {
            case .warmup:
                Text("Get in frame").font(.largeTitle.weight(.bold))
                Text("Sit back until your head, shoulders and both hands are in the picture. Light from in front of you works best.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            case .sign(let gloss, let review):
                Text(review ? "Sign it again from memory" : "Now you sign it")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Gloss(sign: gloss, size: 56)
                if !review {
                    Text(Course.sign(gloss).how)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                Instruction(practiceOnly: practiceOnly)
            case .sentence(let glosses, let english):
                Text(english)
                    .font(.title.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                GlossSentence(glosses: glosses, grades: feedback?.grades ?? [])
                Text("ASL word order. Pause briefly between signs.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Instruction(practiceOnly: practiceOnly)
            default:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Instruction: View {
    let practiceOnly: Bool

    var body: some View {
        Label(practiceOnly ? "Sign it in the mirror, then tap I signed it."
                           : "Tap Start signing, sign after the count, then lower your hands.",
              systemImage: practiceOnly ? "hand.raised" : "timer")
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }
}

/// A sentence written as ASL glosses, each marked once it's graded.
struct GlossSentence: View {
    let glosses: [String]
    let grades: [SignGrade]

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach(Array(glosses.enumerated()), id: \.offset) { i, gloss in
                let verdict = i < grades.count ? grades[i].verdict : nil
                VStack(spacing: 6) {
                    Gloss(sign: gloss, size: 30)
                        .foregroundStyle(verdict == .miss ? Theme.danger : Color.primary)
                    Capsule()
                        .fill(verdict == nil ? Theme.fill : verdict == .miss ? Theme.danger : Theme.success)
                        .frame(height: 4)
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Course.sign(gloss).word + (verdict.map { $0 == .miss ? ", missed" : ", correct" } ?? ""))
            }
        }
        .animation(.easeOut(duration: 0.25), value: grades.count)
    }
}

/// A new sign, set like a dictionary entry.
struct LearnCard: View {
    let sign: SignInfo

    private var steps: [String] {
        sign.how.split(separator: ".").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { $0 + "." }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("New sign").font(.title3).foregroundStyle(.secondary)
                Gloss(sign: sign.gloss, size: 64)
                Text("means \u{201C}\(sign.meaning)\u{201D}")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            // The how-to really is a sequence, so it's numbered.
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text("\(i + 1)")
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                            .frame(width: 26, height: 26)
                            .background(Theme.accent.opacity(0.12), in: Circle())
                        Text(text).font(.title3)
                    }
                }
            }
            Label { Text(sign.tip) } icon: { Image(systemName: "lightbulb").foregroundStyle(Theme.xp) }
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24)
        .padding(.bottom, 24)
    }
}

struct QuizCard: View {
    let sign: SignInfo
    let options: [SignInfo]
    @Binding var choice: String?
    let locked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Which sign is this?").font(.largeTitle.weight(.bold)).padding(.top, 24)
            Text(sign.how)
                .font(.title3)
                .padding(.leading, 16)
                .overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: 4) }
            VStack(spacing: 10) {
                ForEach(options, id: \.gloss) { option in
                    QuizOption(option: option, selected: choice == option.gloss, reveal: reveal(option)) {
                        if !locked { choice = option.gloss }
                    }
                }
            }
        }
        .padding(.bottom, 24)
    }

    /// After checking: the right answer turns green, a wrong pick red.
    private func reveal(_ option: SignInfo) -> QuizOption.Reveal? {
        guard locked else { return nil }
        if option.gloss == sign.gloss { return .right }
        return choice == option.gloss ? .wrong : nil
    }
}

private struct QuizOption: View {
    enum Reveal { case right, wrong }
    let option: SignInfo
    let selected: Bool
    let reveal: Reveal?
    let pick: () -> Void

    var body: some View {
        let tint: Color = reveal == .right ? Theme.success : reveal == .wrong ? Theme.danger : Theme.accent
        Button(action: pick) {
            HStack(spacing: 14) {
                Image(systemName: reveal == .right ? "checkmark.circle.fill" : reveal == .wrong ? "xmark.circle.fill"
                                  : selected ? "largecircle.fill.circle" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected || reveal != nil ? tint : Color.secondary)
                Gloss(sign: option.gloss, size: 24)
                Spacer()
                Text(option.meaning).font(.body).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(selected || reveal != nil ? tint.opacity(0.1) : Theme.surface,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected || reveal != nil ? tint : Color.clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Countdown, recording and checking, drawn over the live camera.
struct CameraStatusOverlay: View {
    @ObservedObject var tracker: CameraTracker
    @ObservedObject var capture: SignCapture
    let step: LessonStep
    let warmupProgress: Double

    var body: some View {
        ZStack {
            switch capture.phase {
            case .countdown(let n):
                Color.black.opacity(0.25)
                Text("\(n)")
                    .font(.system(size: 140, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: 20)
                    .id(n)
                    .transition(.asymmetric(insertion: .scale(scale: 1.3).combined(with: .opacity), removal: .opacity))
                    .accessibilityLabel("Starting in \(n)")
            case .checking:
                Color.black.opacity(0.35)
                ProgressView().controlSize(.large).tint(.white)
                    .accessibilityLabel("Checking your sign")
            default:
                EmptyView()
            }
            VStack {
                HStack {
                    if capture.phase == .recording {
                        Label("Recording", systemImage: "record.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Theme.danger, in: Capsule())
                    }
                    Spacer()
                    HandsBadge(count: tracker.handCount, bodySeen: tracker.bodyInFrame)
                }
                Spacer()
                if step == .warmup {
                    WarmupMeter(progress: warmupProgress)
                } else if capture.phase == .recording {
                    Text("Lower your hands when you're done")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
            .padding(16)
            if tracker.status == .starting || tracker.status == .idle {
                ProgressView().controlSize(.large).tint(.white)
                    .accessibilityLabel("Starting the camera")
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.3), value: capture.phase)
    }
}

private struct WarmupMeter: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: progress >= 1 ? "checkmark.circle.fill" : "hand.raised.fingers.spread")
            Gauge(value: progress) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(Theme.success)
        }
        .font(.headline)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .frame(maxWidth: 320)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Both hands held \(Int(progress * 100)) percent")
    }
}

private struct HandsBadge: View {
    let count: Int
    let bodySeen: Bool

    var body: some View {
        let ok = count > 0 && bodySeen
        Label(count == 0 ? "No hands" : count == 1 ? "1 hand" : "2 hands",
              systemImage: ok ? "hand.raised.fill" : "hand.raised.slash")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .foregroundStyle(ok ? Theme.success : Color.white)
    }
}

struct NoCameraCard: View {
    let status: CameraTracker.Status
    let modelError: String?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "video.slash")
        } description: {
            Text(detail)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface)
    }

    private var title: String {
        switch status {
        case .denied: return "Camera access is off"
        case .unavailable: return "No camera available"
        default: return "Sign checking is unavailable"
        }
    }

    private var detail: String {
        let practice = "You can still practice: sign along, then tap I signed it."
        switch status {
        case .denied: return practice + " To have signs checked, turn on the camera in Settings › SignSpeak."
        case .unavailable(let why): return why + " " + practice
        default: return [modelError, practice].compactMap { $0 }.joined(separator: " ")
        }
    }
}

struct FeedbackSheet: View {
    let feedback: Feedback
    let primary: () -> Void
    let secondary: () -> Void

    var body: some View {
        let color: Color = feedback.tone == .good ? Theme.success : feedback.tone == .bad ? Theme.danger : Theme.streak
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: feedback.tone == .good ? "checkmark.circle.fill" : feedback.tone == .bad ? "xmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(color)
                    .symbolEffect(.bounce, value: feedback.title)
                VStack(alignment: .leading, spacing: 3) {
                    Text(feedback.title).font(.title3.weight(.bold)).foregroundStyle(color)
                    Text(feedback.detail).font(.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 12) {
                if let title = feedback.secondaryTitle {
                    Button(action: secondary) { ActionLabel(title: title) }
                        .secondaryAction()
                        .frame(maxWidth: 240)
                }
                Button(action: primary) { ActionLabel(title: feedback.primaryTitle) }
                    .primaryAction(feedback.tone == .good ? Theme.success : Theme.accent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.08))
        .background(.bar)
        .overlay(alignment: .top) { Rectangle().fill(color.opacity(0.5)).frame(height: 2) }
    }
}

struct DoneOverlay: View {
    @EnvironmentObject private var app: AppModel
    let lesson: Lesson
    let xp: Int
    let stars: Int
    let close: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            ConfettiView().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Lesson complete").font(.system(size: 44, weight: .bold, design: .serif))
                    Text(lesson.title).font(.title3).foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < stars ? "star.fill" : "star")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(i < stars ? Theme.xp : Color.secondary.opacity(0.4))
                            .scaleEffect(shown ? 1 : 0.4)
                            .opacity(shown ? 1 : 0)
                            .animation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.2 + Double(i) * 0.12), value: shown)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(stars) of 3 stars")
                HStack(spacing: 40) {
                    Stat(value: "+\(xp)", label: "XP earned", color: Theme.xp)
                    Stat(value: "\(app.streak)", label: "day streak", color: Theme.streak)
                }
                Text(stars == 3 ? "No misses and no skips." : "Replay it from your path any time to earn all three stars.")
                    .foregroundStyle(.secondary)
                VStack(spacing: 12) {
                    if let next = Course.nextLessonId(after: lesson.id), let nextLesson = Course.lesson(next) {
                        Button {
                            close()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.openLesson = nextLesson }
                        } label: { ActionLabel(title: "Next lesson: \(nextLesson.title)") }
                            .primaryAction()
                            .keyboardShortcut(.defaultAction)
                    }
                    Button(action: close) { ActionLabel(title: "Back to lessons") }
                        .secondaryAction()
                }
                .frame(maxWidth: 380)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(32)
        }
        .onAppear { shown = true }
    }
}

private struct Stat: View {
    let value: String, label: String, color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 34, weight: .semibold, design: .serif).monospacedDigit()).foregroundStyle(color)
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct OutOfHeartsOverlay: View {
    let restart: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                HeartRow(hearts: 0)
                Text("Out of hearts").font(.system(size: 40, weight: .bold, design: .serif))
                Text("Three misses ends a lesson. Start it again. The signs you've just practiced will come easier.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                VStack(spacing: 12) {
                    Button(action: restart) { ActionLabel(title: "Restart lesson") }
                        .primaryAction()
                        .keyboardShortcut(.defaultAction)
                    Button(action: close) { ActionLabel(title: "Back to lessons") }
                        .secondaryAction()
                }
                .frame(maxWidth: 380)
                .padding(.top, 8)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(32)
        }
    }
}
