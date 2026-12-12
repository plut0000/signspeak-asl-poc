import Foundation

/// Saved on this device only. No account, no server.
struct Progress: Codable, Equatable {
    var xp = 0
    /// lessonId → best stars (1–3).
    var completed: [String: Int] = [:]
    var streakCount = 0
    /// Local calendar day of the last finished lesson, YYYY-MM-DD.
    var streakLast = ""

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func previousDay(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return "" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let date = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2] - 1)) else { return "" }
        return dayKey(date, calendar: cal)
    }

    /// The streak still counts if you practiced today or yesterday.
    func liveStreak(today: String) -> Int {
        guard !streakLast.isEmpty else { return 0 }
        return streakLast == today || streakLast == Self.previousDay(today) ? streakCount : 0
    }

    func practicedToday(_ today: String) -> Bool { streakLast == today }

    func completing(lesson id: String, xp gained: Int, stars: Int, today: String) -> Progress {
        var next = self
        next.xp += max(0, gained)
        next.completed[id] = max(completed[id] ?? 0, stars)
        next.streakCount = streakLast == today ? streakCount : streakLast == Self.previousDay(today) ? streakCount + 1 : 1
        next.streakLast = today
        return next
    }

    /// First lesson not finished yet; nil once the whole course is done.
    var currentLessonId: String? { Course.allLessons.first { completed[$0.id] == nil }?.id }

    /// A lesson opens once every lesson before it is finished.
    func unlocked(_ lessonId: String) -> Bool {
        for lesson in Course.allLessons {
            if lesson.id == lessonId { return true }
            if completed[lesson.id] == nil { return false }
        }
        return false
    }

    /// 3 stars: no misses or skips. 2: one. 1: finished.
    static func stars(misses: Int, skips: Int) -> Int {
        let slips = misses + skips
        return slips == 0 ? 3 : slips == 1 ? 2 : 1
    }
}
