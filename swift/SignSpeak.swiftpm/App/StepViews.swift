import SwiftUI

/// The card next to the camera: what to sign, and how.
struct StepPrompt: View {
    let step: LessonStep
    let feedback: Feedback?
    let practiceOnly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch step {
            case .warmup:
                Label("Camera warm-up", systemImage: "camera.fill").font(.subheadline.weight(.bold)).foregroundStyle(Theme.success)
                Text("Show us both hands").font(.largeTitle.weight(.heavy))
                Text("Sit back so your head, shoulders and both hands fit in the frame. Good light in front of you helps a lot.")
                    .foregroundStyle(Theme.muted)
            case .sign(let gloss, let review):
                let sign = Course.sign(gloss)
                Label(review ? "Review" : "Your turn", systemImage: sign.symbol).font(.subheadline.weight(.bold)).foregroundStyle(Theme.success)
                Text("Sign \"\(sign.word)\"").font(.largeTitle.weight(.heavy))
                Text(sign.how).foregroundStyle(Theme.muted)
                Text(practiceOnly ? "Sign it on your own, then tap I signed it."
                                  : "Tap Check my sign, wait for the count, sign it, then drop your hands.")
                    .font(.callout).foregroundStyle(Theme.muted.opacity(0.8))
            case .sentence(let glosses, let english):
                Label("Full sentence", systemImage: "text.bubble.fill").font(.subheadline.weight(.bold)).foregroundStyle(Theme.berry)
                Text(english).font(.largeTitle.weight(.heavy))
                SentenceChips(glosses: glosses, grades: feedback?.grades ?? [])
                Text("Sign each word in order with a tiny pause between. Drop your hands when you're done.")
                    .font(.callout).foregroundStyle(Theme.muted)
            default:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

struct SentenceChips: View {
    let glosses: [String]
    let grades: [SignGrade]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(glosses.enumerated()), id: \.offset) { i, gloss in
                let verdict = i < grades.count ? grades[i].verdict : nil
                HStack(spacing: 5) {
                    if let verdict {
                        Image(systemName: verdict == .miss ? "xmark" : "checkmark").font(.caption.weight(.heavy))
                    }
                    Text(Course.sign(gloss).word.uppercased()).font(.headline.weight(.heavy))
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(verdict == nil ? Color.white : Color.black)
                .background(verdict == nil ? Theme.cardRaised : verdict == .miss ? Theme.danger : Theme.success,
                            in: Capsule())
                .accessibilityLabel(Course.sign(gloss).word + (verdict.map { $0 == .miss ? ", missed" : ", passed" } ?? ""))
            }
        }
    }
}

struct LearnCard: View {
    let sign: SignInfo

    var body: some View {
        VStack(spacing: 18) {
            Text("New sign").font(.subheadline.weight(.bold)).foregroundStyle(Theme.success).padding(.top, 24)
            Image(systemName: sign.symbol)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(Theme.success)
                .frame(width: 128, height: 128)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .accessibilityHidden(true)
            Text(sign.word).font(.system(size: 48, weight: .heavy, design: .rounded))
            Text("means \"\(sign.meaning)\"").foregroundStyle(Theme.muted)
            VStack(alignment: .leading, spacing: 12) {
                Label { Text(sign.how) } icon: { Image(systemName: "hand.point.up.left.fill").foregroundStyle(Theme.success) }
                Label { Text(sign.tip) } icon: { Image(systemName: "lightbulb.fill").foregroundStyle(Theme.gold) }
            }
            .font(.title3)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .frame(maxWidth: .infinity)
    }
}

struct QuizCard: View {
    let sign: SignInfo
    let options: [SignInfo]
    @Binding var choice: String?
    let locked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Quick quiz").font(.subheadline.weight(.bold)).foregroundStyle(Theme.trace).padding(.top, 24)
            Text("Which sign is this?").font(.largeTitle.weight(.heavy))
            Text(sign.how)
                .font(.title3)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            ForEach(options, id: \.gloss) { option in
                let selected = choice == option.gloss
                let showRight = locked && option.gloss == sign.gloss
                Button {
                    if !locked { choice = option.gloss }
                } label: {
                    HStack {
                        Image(systemName: option.symbol).frame(width: 30)
                        Text(option.word).font(.title3.weight(.bold))
                        Spacer()
                        if showRight { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success) }
                    }
                    .padding(18)
                    .background(selected ? Theme.trace.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(showRight ? Theme.success : selected ? Theme.trace : Theme.line, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Countdown, recording and checking states drawn over the camera.
struct CameraStatusOverlay: View {
    @ObservedObject var tracker: CameraTracker
    @ObservedObject var capture: SignCapture
    let step: LessonStep
    let warmupProgress: Double

    var body: some View {
        ZStack {
            switch capture.phase {
            case .countdown(let n):
                Color.black.opacity(0.35)
                Text("\(n)")
                    .font(.system(size: 120, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .id(n)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
            case .checking:
                Color.black.opacity(0.45)
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large).tint(.white)
                    Text("Checking…").font(.headline)
                }
            default:
                EmptyView()
            }
            VStack {
                HStack {
                    if capture.phase == .recording {
                        Label("Signing", systemImage: "circle.fill")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Theme.danger, in: Capsule())
                    }
                    Spacer()
                    HandsBadge(count: tracker.handCount, bodySeen: tracker.bodyInFrame)
                }
                Spacer()
                if step == .warmup {
                    ProgressView(value: warmupProgress).tint(Theme.success).scaleEffect(x: 1, y: 3)
                        .padding(.horizontal, 30).padding(.bottom, 24)
                } else if capture.phase == .recording {
                    Text("Drop your hands when you're done")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(.bottom, 16)
                }
            }
            .padding(14)
            if tracker.status == .starting || tracker.status == .idle {
                ProgressView("Starting camera…").tint(.white)
            }
        }
        .animation(.spring(response: 0.3), value: capture.phase)
    }
}

private struct HandsBadge: View {
    let count: Int
    let bodySeen: Bool

    var body: some View {
        let ok = count > 0 && bodySeen
        Label(count == 0 ? "No hands" : count == 1 ? "1 hand" : "2 hands",
              systemImage: ok ? "hand.raised.fill" : "hand.raised.slash")
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(ok ? Theme.success.opacity(0.85) : Color.black.opacity(0.55), in: Capsule())
            .foregroundStyle(ok ? Color.black : Color.white)
    }
}

struct NoCameraCard: View {
    let status: CameraTracker.Status
    let modelError: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "video.slash.fill").font(.system(size: 44)).foregroundStyle(Theme.muted)
            Text(title).font(.title3.weight(.heavy)).multilineTextAlignment(.center)
            Text(detail).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.card)
    }

    private var title: String {
        switch status {
        case .denied: return "Camera is turned off for SignSpeak"
        case .unavailable: return "No camera here"
        default: return "Sign checks aren't available"
        }
    }

    private var detail: String {
        switch status {
        case .denied: return "You can still practice: sign along and tap I signed it. To get live checks, allow the camera in Settings › SignSpeak."
        case .unavailable(let why): return why + " You can still practice: sign along and tap I signed it."
        default: return (modelError ?? "") + " You can still practice: sign along and tap I signed it."
        }
    }
}

struct FeedbackSheet: View {
    let feedback: Feedback
    let primary: () -> Void
    let secondary: () -> Void

    var body: some View {
        let color: Color = feedback.tone == .good ? Theme.success : feedback.tone == .bad ? Theme.danger : Theme.gold
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: feedback.tone == .good ? "checkmark.circle.fill" : feedback.tone == .bad ? "xmark.circle.fill" : "questionmark.circle.fill")
                    .font(.system(size: 34))
                VStack(alignment: .leading, spacing: 2) {
                    Text(feedback.title).font(.title2.weight(.heavy))
                    Text(feedback.detail).font(.body).foregroundStyle(Color.white.opacity(0.85))
                }
            }
            .foregroundStyle(color)
            .accessibilityElement(children: .combine)
            HStack(spacing: 14) {
                if let title = feedback.secondaryTitle {
                    Button(title, action: secondary).buttonStyle(.chunkyQuiet).frame(maxWidth: 220)
                }
                Button(feedback.primaryTitle, action: primary)
                    .buttonStyle(.chunky(color))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.14))
        .background(Theme.background)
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
            Theme.background.ignoresSafeArea()
            ConfettiView().ignoresSafeArea()
            VStack(spacing: 22) {
                Text("Lesson complete!").font(.system(size: 44, weight: .heavy, design: .rounded))
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < stars ? "star.fill" : "star")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(i < stars ? Theme.gold : Theme.muted)
                            .scaleEffect(shown ? 1 : 0.2)
                            .animation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.25 + Double(i) * 0.15), value: shown)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(stars) of 3 stars")
                HStack(spacing: 14) {
                    StatTile(icon: "star.fill", color: Theme.gold, value: "+\(xp)", label: "XP")
                    StatTile(icon: "flame.fill", color: Theme.flame, value: "\(app.streak)", label: app.streak == 1 ? "day streak" : "days streak")
                }
                Text(stars == 3 ? "Flawless. Your hands are getting fluent." : "Every sign you practice sticks a little better.")
                    .foregroundStyle(Theme.muted)
                VStack(spacing: 12) {
                    if let next = Course.nextLessonId(after: lesson.id), let nextLesson = Course.lesson(next) {
                        Button("Next: \(nextLesson.title)") {
                            close()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.openLesson = nextLesson }
                        }
                        .buttonStyle(.chunky)
                        .keyboardShortcut(.defaultAction)
                    }
                    Button("Back to my path", action: close).buttonStyle(.chunkyQuiet)
                }
                .frame(maxWidth: 360)
            }
            .padding(30)
        }
        .onAppear { shown = true }
    }
}

private struct StatTile: View {
    let icon: String, color: Color, value: String, label: String
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.title.weight(.heavy).monospacedDigit())
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .frame(width: 130, height: 110)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct OutOfHeartsOverlay: View {
    let restart: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            Theme.background.opacity(0.96).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "heart.slash.fill").font(.system(size: 64)).foregroundStyle(Theme.danger)
                Text("Out of hearts").font(.largeTitle.weight(.heavy))
                Text("No worries. Everyone fumbles a sign or two. Run it back and it'll click.")
                    .foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                Button("Try the lesson again", action: restart).buttonStyle(.chunky).keyboardShortcut(.defaultAction)
                Button("Back to my path", action: close).buttonStyle(.chunkyQuiet)
            }
            .frame(maxWidth: 380)
            .padding(30)
        }
    }
}
