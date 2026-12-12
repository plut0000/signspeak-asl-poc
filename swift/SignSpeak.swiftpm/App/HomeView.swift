import SwiftUI

/// The lesson path: units, then lesson bubbles on a winding trail.
struct HomeView: View {
    @EnvironmentObject private var app: AppModel
    @State private var showAbout = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 28) {
                        intro
                        ForEach(Course.units) { unit in
                            UnitSection(unit: unit)
                        }
                        Text("Signs vary by region and signer. These are common ways to make them.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 32)
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    if let id = app.progress.currentLessonId { scroller.scrollTo(id, anchor: .center) }
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .principal) { StatsBar() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAbout = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("About SignSpeak")
                }
            }
            .toolbarBackground(Theme.background, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(item: $app.openLesson) { lesson in
            LessonView(lesson: lesson)
                .environmentObject(app)
        }
        .sheet(isPresented: $showAbout) { AboutView() }
    }

    private var intro: some View {
        VStack(spacing: 10) {
            Image(systemName: "hand.wave.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.success)
                .padding(.top, 20)
            Text("Learn to sign, one word at a time")
                .font(.title.weight(.heavy))
                .multilineTextAlignment(.center)
            Text("Short ASL lessons. Your camera checks each sign right here on this device: no internet, nothing uploaded.")
                .font(.body)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            if app.progress.completed.isEmpty {
                Button("Start lesson 1") { app.openLesson = Course.allLessons.first }
                    .buttonStyle(.chunky)
                    .frame(maxWidth: 320)
                    .padding(.top, 6)
            }
        }
    }
}

struct StatsBar: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        HStack(spacing: 18) {
            Label("\(app.streak)", systemImage: "flame.fill")
                .foregroundStyle(app.progress.practicedToday(app.today) ? Theme.flame : Theme.muted)
                .accessibilityLabel("\(app.streak) day streak")
            Label("\(app.progress.xp) XP", systemImage: "star.fill")
                .foregroundStyle(Theme.gold)
                .accessibilityLabel("\(app.progress.xp) experience points")
        }
        .font(.headline.weight(.heavy).monospacedDigit())
    }
}

private struct UnitSection: View {
    @EnvironmentObject private var app: AppModel
    let unit: CourseUnit

    var body: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(unit.title).font(.title2.weight(.heavy))
                Text(unit.blurb).font(.subheadline).foregroundStyle(Color.black.opacity(0.7))
            }
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Theme.color(unit.color), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { index, lesson in
                LessonBubble(lesson: lesson, color: Theme.color(unit.color))
                    .offset(x: [0, 70, 0, -70][index % 4])
                    .id(lesson.id)
            }
        }
    }
}

private struct LessonBubble: View {
    @EnvironmentObject private var app: AppModel
    let lesson: Lesson
    let color: Color
    @State private var pulse = false

    var body: some View {
        let stars = app.progress.completed[lesson.id] ?? 0
        let unlocked = app.progress.unlocked(lesson.id)
        let current = app.progress.currentLessonId == lesson.id

        Button {
            if unlocked { app.openLesson = lesson }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(unlocked ? color.blended(with: .black, 0.35) : Theme.cardRaised.blended(with: .black, 0.4))
                        .offset(y: 6)
                    Circle()
                        .fill(unlocked ? color : Theme.cardRaised)
                    Image(systemName: stars > 0 ? "checkmark" : unlocked ? "hand.raised.fill" : "lock.fill")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(unlocked ? Color.black : Theme.muted)
                    if current {
                        Circle().stroke(color.opacity(0.5), lineWidth: 5)
                            .scaleEffect(pulse ? 1.28 : 1.12)
                            .opacity(pulse ? 0 : 1)
                    }
                }
                .frame(width: 84, height: 84)
                Text(lesson.title).font(.headline)
                    .foregroundStyle(unlocked ? Color.white : Theme.muted)
                HStack(spacing: 3) {
                    if stars > 0 {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: i < stars ? "star.fill" : "star")
                                .foregroundStyle(i < stars ? Theme.gold : Theme.muted)
                        }
                    } else {
                        Text(current ? "\(lesson.blurb) · \(lesson.minutes) min" : lesson.blurb)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .font(.caption.weight(.semibold))
            }
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lesson.title). \(lesson.blurb). " + (unlocked ? (stars > 0 ? "\(stars) of 3 stars." : "Ready.") : "Locked. Finish the lessons before it first."))
        .accessibilityAddTraits(.isButton)
        .onAppear {
            guard current else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

struct AboutView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                Section("How it works") {
                    Text("Apple's Vision framework finds your body and hands in each camera frame. A small neural network (a two-layer BiLSTM) reads the motion and scores it against 200 ASL signs. It all runs on this device, with no internet connection.")
                    Text("A lesson already knows which sign it asked for, so it only has to see that sign near the top of the model's guesses. If the camera can't see you well, you can always skip.")
                }
                Section("Credits") {
                    Text("Sign model trained on keypoints from the ASL Citizen dataset (Microsoft Research), a community-sourced collection of isolated ASL signs.")
                    Text("Built with SwiftUI, AVFoundation, Vision and Accelerate.")
                }
                Section("Good to know") {
                    Text("This is a practice tool, not a replacement for Deaf teachers or the Deaf community. Signs vary by region and signer.")
                }
                Section {
                    Button("Reset my progress", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("About SignSpeak")
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Reset XP, stars and streak?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { app.resetProgress() }
            }
        }
        .preferredColorScheme(.dark)
    }
}
