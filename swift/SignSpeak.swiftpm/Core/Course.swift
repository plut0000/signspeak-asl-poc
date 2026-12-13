import Foundation

/// The course: units → lessons → steps. Every sign the camera checks is one of
/// the model's 200 signs (the Linux checks make sure). Signs the model can't
/// read, like THANK YOU, HELP, PLEASE, YES or NO, are left out on purpose.
/// Handshape notes describe one common way to make each sign; signs vary by
/// region and signer.
struct SignInfo {
    let gloss: String
    let word: String
    let meaning: String
    let how: String
    let tip: String
    /// SF Symbol shown on the lesson card.
    let symbol: String
}

enum LessonStep: Equatable {
    case warmup
    case learn(String)
    case sign(String, review: Bool = false)
    case quiz(String, others: [String])
    case sentence([String], english: String)

    var xp: Int {
        switch self {
        case .sentence: return 15
        case .sign: return 10
        case .quiz: return 5
        default: return 0
        }
    }

    var usesCamera: Bool {
        switch self {
        case .warmup, .sign, .sentence: return true
        default: return false
        }
    }
}

struct Lesson: Identifiable {
    let id: String
    let title: String
    let blurb: String
    let minutes: Int
    let steps: [LessonStep]

    /// Signs this lesson introduces or reviews, in order of first use.
    var signs: [String] {
        var seen: [String] = []
        for step in steps {
            let used: [String]
            switch step {
            case .learn(let g), .sign(let g, _): used = [g]
            case .sentence(let g, _): used = g
            default: used = []
            }
            for g in used where !seen.contains(g) { seen.append(g) }
        }
        return seen
    }
}

enum UnitColor { case signal, trace, berry }

struct CourseUnit: Identifiable {
    let id: String
    let title: String
    let blurb: String
    let color: UnitColor
    let lessons: [Lesson]
}

enum Course {
    static let heartsPerLesson = 3

    static let signs: [String: SignInfo] = {
        let list = [
            SignInfo(gloss: "HELLO", word: "hello", meaning: "Hello",
                     how: "Flat hand, fingertips by the side of your forehead. Move it out and away, like a little salute.",
                     tip: "Smile! Your face is part of ASL.", symbol: "hand.wave"),
            SignInfo(gloss: "NAME", word: "name", meaning: "Name",
                     how: "Make an H with both hands: index and middle fingers out, side by side. Tap the top H on the bottom one twice so they make an X.",
                     tip: "Keep it small and in front of your chest.", symbol: "person.text.rectangle"),
            SignInfo(gloss: "WHAT1", word: "what", meaning: "What?",
                     how: "Both hands open, palms up, in front of you. Give them a small shake side to side.",
                     tip: "Scrunch your eyebrows. That's how ASL asks a what or why question.", symbol: "questionmark.bubble"),
            SignInfo(gloss: "FINE1", word: "fine", meaning: "Fine",
                     how: "Open hand, fingers spread wide. Tap your thumb on your chest.",
                     tip: "Two quick taps is plenty.", symbol: "hand.thumbsup"),
            SignInfo(gloss: "UNDERSTAND", word: "understand", meaning: "Understand",
                     how: "Hold a fist by the side of your forehead, then flick your index finger straight up, like a light bulb turning on.",
                     tip: "A little nod sells it.", symbol: "lightbulb"),
            SignInfo(gloss: "WANT1", word: "want", meaning: "Want",
                     how: "Both hands in front of you, palms up, fingers curved like claws. Pull them back toward you.",
                     tip: "Think of grabbing something and bringing it close.", symbol: "hand.draw"),
            SignInfo(gloss: "EAT1", word: "eat", meaning: "Eat",
                     how: "Bunch your fingertips together and tap them on your lips, twice.",
                     tip: "Like you're popping a snack in your mouth.", symbol: "fork.knife"),
            SignInfo(gloss: "MORNING", word: "morning", meaning: "Morning",
                     how: "Lay your other hand in the bend of your elbow. Raise your forearm from flat to upright, palm facing you, like the sun coming up.",
                     tip: "Keep both hands in the frame. The sun rises in front of your chest.", symbol: "sunrise"),
            SignInfo(gloss: "NIGHT1", word: "night", meaning: "Night",
                     how: "Hold your other arm flat in front of you. Curve your hand over its wrist and tip it down, like the sun setting.",
                     tip: "Slow and smooth beats fast.", symbol: "moon.stars"),
            SignInfo(gloss: "WORK", word: "work", meaning: "Work",
                     how: "Make two fists, palms down. Tap the wrist of your top fist on the back of the bottom one, twice.",
                     tip: "Like knocking, but with your wrist.", symbol: "hammer"),
            SignInfo(gloss: "PAIN", word: "pain", meaning: "Pain / hurt",
                     how: "Point both index fingers at each other in front of you and twist them in opposite directions.",
                     tip: "A wince on your face makes it clear.", symbol: "bandage"),
            SignInfo(gloss: "HOSPITAL1", word: "hospital", meaning: "Hospital",
                     how: "Make an H (index and middle fingers together). Draw a small cross on your upper arm: down, then across.",
                     tip: "Turn a little so the camera can see your arm.", symbol: "cross.case"),
            SignInfo(gloss: "FINISH", word: "finish", meaning: "Finished / done",
                     how: "Hold up both open hands, palms facing you. Flip them out so your palms face away.",
                     tip: "One crisp flip. It's also how ASL says \"already\".", symbol: "checkmark.seal"),
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.gloss, $0) })
    }()

    static let units: [CourseUnit] = [
        CourseUnit(id: "hi", title: "Say hi", blurb: "Greetings and your very first sentence.", color: .signal, lessons: [
            Lesson(id: "hi-1", title: "Hello there", blurb: "Greet someone and ask their name.", minutes: 3, steps: [
                .warmup,
                .learn("HELLO"), .sign("HELLO"),
                .learn("NAME"), .sign("NAME"),
                .quiz("NAME", others: ["HELLO", "WHAT1"]),
                .learn("WHAT1"), .sign("WHAT1"),
                .quiz("HELLO", others: ["NAME", "WHAT1"]),
                .sentence(["HELLO", "NAME", "WHAT1"], english: "Hi! What's your name?"),
            ]),
            Lesson(id: "hi-2", title: "All good", blurb: "Say how you are and that you follow.", minutes: 3, steps: [
                .sign("HELLO", review: true),
                .learn("FINE1"), .sign("FINE1"),
                .learn("UNDERSTAND"), .sign("UNDERSTAND"),
                .quiz("UNDERSTAND", others: ["FINE1", "NAME"]),
                .quiz("FINE1", others: ["HELLO", "UNDERSTAND"]),
                .sentence(["HELLO", "FINE1"], english: "Hi, I'm good!"),
            ]),
        ]),
        CourseUnit(id: "everyday", title: "Everyday words", blurb: "Food, time of day and work.", color: .trace, lessons: [
            Lesson(id: "everyday-1", title: "Snack time", blurb: "Ask for food.", minutes: 3, steps: [
                .learn("WANT1"), .sign("WANT1"),
                .learn("EAT1"), .sign("EAT1"),
                .quiz("EAT1", others: ["WANT1", "FINE1"]),
                .quiz("WANT1", others: ["EAT1", "NAME"]),
                .sentence(["WANT1", "EAT1"], english: "I want to eat."),
            ]),
            Lesson(id: "everyday-2", title: "Day and night", blurb: "Talk about your day.", minutes: 4, steps: [
                .learn("MORNING"), .sign("MORNING"),
                .learn("NIGHT1"), .sign("NIGHT1"),
                .quiz("NIGHT1", others: ["MORNING", "WORK"]),
                .learn("WORK"), .sign("WORK"),
                .quiz("WORK", others: ["EAT1", "NIGHT1"]),
                .sentence(["MORNING", "WORK"], english: "I work in the morning."),
            ]),
        ]),
        CourseUnit(id: "sentences", title: "Short sentences", blurb: "Put it all together.", color: .berry, lessons: [
            Lesson(id: "sentences-1", title: "Not feeling great", blurb: "Say you are hurt and need help.", minutes: 3, steps: [
                .learn("PAIN"), .sign("PAIN"),
                .learn("HOSPITAL1"), .sign("HOSPITAL1"),
                .quiz("HOSPITAL1", others: ["PAIN", "WORK"]),
                .sentence(["PAIN", "HOSPITAL1"], english: "I'm hurt. I need a hospital."),
            ]),
            Lesson(id: "sentences-2", title: "All done", blurb: "Say something is done, then review.", minutes: 4, steps: [
                .learn("FINISH"), .sign("FINISH"),
                .quiz("FINISH", others: ["WORK", "UNDERSTAND"]),
                .sentence(["WORK", "FINISH"], english: "Work's done!"),
                .sign("EAT1", review: true),
                .sentence(["HELLO", "WANT1", "EAT1"], english: "Hi, I want to eat."),
            ]),
        ]),
    ]

    static let allLessons: [Lesson] = units.flatMap(\.lessons)

    static func lesson(_ id: String) -> Lesson? { allLessons.first { $0.id == id } }

    static func unit(of lessonId: String) -> CourseUnit? {
        units.first { $0.lessons.contains { $0.id == lessonId } }
    }

    static func nextLessonId(after id: String) -> String? {
        guard let i = allLessons.firstIndex(where: { $0.id == id }), i + 1 < allLessons.count else { return nil }
        return allLessons[i + 1].id
    }

    static func sign(_ gloss: String) -> SignInfo {
        signs[gloss] ?? SignInfo(gloss: gloss, word: gloss.lowercased(), meaning: gloss, how: "", tip: "", symbol: "hand.raised")
    }
}
