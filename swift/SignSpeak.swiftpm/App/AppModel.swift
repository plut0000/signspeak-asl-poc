import Foundation
import SwiftUI

/// App-wide state: saved progress and the on-device sign model.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var progress: Progress
    @Published private(set) var model: SignModel?
    @Published private(set) var modelError: String?
    @Published var openLesson: Lesson?

    private static let key = "signspeak.progress.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Progress.self, from: data) {
            progress = saved
        } else {
            progress = Progress()
        }
        Task.detached(priority: .userInitiated) {
            do {
                let model = try SignModel.loadFromBundle()
                await MainActor.run { self.model = model }
            } catch {
                await MainActor.run { self.modelError = String(describing: error) }
            }
        }
    }

    var today: String { Progress.dayKey(Date()) }
    var streak: Int { progress.liveStreak(today: today) }

    func finish(_ lesson: Lesson, xp: Int, stars: Int) {
        progress = progress.completing(lesson: lesson.id, xp: xp, stars: stars, today: today)
        if let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func resetProgress() {
        progress = Progress()
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}

extension SignModel {
    /// Loads `bilstm200.bin` and `labels.json` from the app's resources.
    static func loadFromBundle() throws -> SignModel {
        guard let weights = ResourceFinder.url("bilstm200", "bin") else { throw LoadError.missing("bilstm200.bin") }
        guard let labels = ResourceFinder.url("labels", "json") else { throw LoadError.missing("labels.json") }
        return try SignModel(weights: Data(contentsOf: weights), labels: Data(contentsOf: labels))
    }
}

/// Finds a bundled file however the app was built (Xcode, Swift Playgrounds).
enum ResourceFinder {
    static func url(_ name: String, _ ext: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
        for bundle in Bundle.allBundles {
            if let url = bundle.url(forResource: name, withExtension: ext) { return url }
        }
        // SwiftPM-style resource bundles (AppModule's resources) sit inside the app.
        let fm = FileManager.default
        for dir in [Bundle.main.resourceURL, Bundle.main.bundleURL].compactMap({ $0 }) {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.pathExtension == "bundle" {
                if let url = Bundle(url: item)?.url(forResource: name, withExtension: ext) { return url }
            }
        }
        return nil
    }
}
