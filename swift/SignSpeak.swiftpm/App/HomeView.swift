import SwiftUI

/// The lesson path: each unit is a route of lessons joined by a line,
/// like stops on a map. Done stops are filled, the next one is ringed.
struct HomeView: View {
    @EnvironmentObject private var app: AppModel
    @State private var showAbout = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 36) {
                        header
                        ForEach(Course.units) { unit in
                            UnitRoute(unit: unit)
                        }
                        Text("Signs vary by region and signer. The app teaches one common way to make each.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 24)
                    }
                    .frame(maxWidth: 600, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    if let id = app.progress.currentLessonId, !app.progress.completed.isEmpty {
                        scroller.scrollTo(id, anchor: .center)
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle("Learn ASL")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    StatsBar()
                    Button { showAbout = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("About SignSpeak")
                }
            }
        }
        .tint(Theme.accent)
        .fullScreenCover(item: $app.openLesson) { lesson in
            LessonView(lesson: lesson)
                .environmentObject(app)
        }
        .sheet(isPresented: $showAbout) { AboutView().environmentObject(app) }
    }

    @ViewBuilder
    private var header: some View {
        if let id = app.progress.currentLessonId, let lesson = Course.lesson(id) {
            let fresh = app.progress.completed.isEmpty
            VStack(alignment: .leading, spacing: 14) {
                Text(fresh ? "Sign your first sentence in three minutes. Your camera checks each sign, right on this iPad."
                           : "Up next: \(lesson.title).")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    ForEach(lesson.signs, id: \.self) { Gloss(sign: $0, size: 26) }
                }
                Button { app.openLesson = lesson } label: {
                    ActionLabel(title: fresh ? "Start the first lesson" : "Continue")
                }
                .primaryAction()
                .frame(maxWidth: 340)
                .padding(.top, 4)
            }
        } else {
            Text("You've finished every lesson. Replay any of them to keep your streak going.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}

struct StatsBar: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        HStack(spacing: 14) {
            Label("\(app.streak)", systemImage: "flame.fill")
                .foregroundStyle(app.progress.practicedToday(app.today) ? Theme.streak : Color.secondary)
                .accessibilityLabel(app.streak == 1 ? "1 day streak" : "\(app.streak) day streak")
            Label("\(app.progress.xp)", systemImage: "star.fill")
                .foregroundStyle(Theme.xp)
                .accessibilityLabel("\(app.progress.xp) XP")
        }
        .labelStyle(.titleAndIcon)
        .font(.subheadline.weight(.semibold).monospacedDigit())
    }
}

private struct UnitRoute: View {
    let unit: CourseUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(unit.title).font(.title2.weight(.bold))
                Text(unit.blurb).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.bottom, 14)
            ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { index, lesson in
                LessonStop(lesson: lesson, color: Theme.color(unit.color),
                           isFirst: index == 0, isLast: index == unit.lessons.count - 1)
                    .id(lesson.id)
            }
        }
    }
}

private struct LessonStop: View {
    @EnvironmentObject private var app: AppModel
    let lesson: Lesson
    let color: Color
    let isFirst: Bool
    let isLast: Bool

    private let node: CGFloat = 30

    var body: some View {
        let stars = app.progress.completed[lesson.id] ?? 0
        let done = stars > 0
        let unlocked = app.progress.unlocked(lesson.id)
        let current = app.progress.currentLessonId == lesson.id

        Button {
            app.openLesson = lesson
        } label: {
            HStack(alignment: .top, spacing: 16) {
                // The route: a line through every stop in the unit.
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        Rectangle().fill(isFirst ? Color.clear : color.opacity(0.35)).frame(width: 3, height: 18)
                        Rectangle().fill(isLast ? Color.clear : color.opacity(0.35)).frame(width: 3)
                    }
                    ZStack {
                        Circle().fill(done ? color : Theme.surface)
                        Circle().strokeBorder(unlocked ? color : Theme.line, lineWidth: done ? 0 : 3)
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        } else if !unlocked {
                            Image(systemName: "lock.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: node, height: node)
                    .padding(.top, 4)
                    .background {
                        if current { Circle().fill(color.opacity(0.18)).frame(width: node + 16, height: node + 16).padding(.top, 4) }
                    }
                }
                .frame(width: node + 16)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(lesson.title).font(.headline)
                        Spacer(minLength: 8)
                        if done {
                            StarRow(stars: stars, size: 12)
                        } else {
                            Text("\(lesson.minutes) min").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Text(lesson.blurb).font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(lesson.signs, id: \.self) { Gloss(sign: $0, size: 15) }
                    }
                    .foregroundStyle(unlocked ? color : Color.secondary)
                }
                .padding(.top, 8)
                .padding(.bottom, 26)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .opacity(unlocked ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lesson.title). \(lesson.blurb)")
        .accessibilityValue(done ? "\(stars) of 3 stars" : unlocked ? "\(lesson.minutes) minutes" : "Locked until you finish the lesson before it")
        .accessibilityAddTraits(.isButton)
    }
}

struct StarRow: View {
    let stars: Int
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: size * 0.25) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .foregroundStyle(i < stars ? Theme.xp : Color.secondary.opacity(0.5))
            }
        }
        .font(.system(size: size, weight: .semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stars) of 3 stars")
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
                    Text("Apple's Vision framework finds your body and hands in each camera frame. A small neural network reads the motion and scores it against 200 ASL signs. Everything runs on this device, offline.")
                    Text("A lesson already knows which sign it asked for, so it passes when that sign is near the top of the model's guesses. If the camera can't see you well, skip the step.")
                }
                Section("Credits") {
                    Text("The sign model was trained on keypoints from ASL Citizen (Microsoft Research), a community-sourced dataset of isolated ASL signs.")
                    Text("Built with SwiftUI, AVFoundation, Vision and Accelerate.")
                }
                Section {
                    Text("SignSpeak is for practice. It doesn't replace learning from Deaf teachers and the Deaf community.")
                }
                Section {
                    Button("Reset progress", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("About SignSpeak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Reset your XP, stars and streak?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset progress", role: .destructive) { app.resetProgress() }
            }
        }
    }
}
