import SwiftUI
import SwiftData

@main
struct HandwritingApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(Theme.accent)
        }
        .modelContainer(for: [PracticeRecord.self, LetterStat.self])
    }
}

/// One finished exercise, stored locally (SwiftData).
@Model
final class PracticeRecord {
    var date: Date
    var lessonTitle: String
    var score: Int
    var avgPressure: Double
    var lateDots: Int
    var slantDeviation: Double
    var recognitionAccuracy: Double?
    var avgSpeed: Double = 0
    var kind: String = ""
    var lessonID: String = ""
    var lettersPerSecond: Double = 0
    var pressureP50: Double = 0
    var pressureP95: Double = 0
    var formScore: Double?
    var reversedStrokes: Int = 0
    /// Ink of weekly benchmark samples, to compare them side by side.
    @Attribute(.externalStorage) var drawingData: Data?

    init(date: Date = .now, lessonTitle: String, score: Int, avgPressure: Double,
         lateDots: Int, slantDeviation: Double, recognitionAccuracy: Double? = nil) {
        self.date = date
        self.lessonTitle = lessonTitle
        self.score = score
        self.avgPressure = avgPressure
        self.lateDots = lateDots
        self.slantDeviation = slantDeviation
        self.recognitionAccuracy = recognitionAccuracy
    }
}

/// How often the on-device recognizer misread a letter you wrote.
@Model
final class LetterStat {
    @Attribute(.unique) var letter: String
    var attempts: Int
    var errors: Int

    init(letter: String, attempts: Int = 0, errors: Int = 0) {
        self.letter = letter
        self.attempts = attempts
        self.errors = errors
    }

    var errorRate: Double { attempts > 0 ? Double(errors) / Double(attempts) : 0 }

    /// Letters with enough samples, worst first.
    static func weakLetters(_ stats: [LetterStat], minAttempts: Int = 3, limit: Int = 4) -> [Character] {
        stats.filter { $0.attempts >= minAttempts && $0.errors > 0 }
            .sorted { $0.errorRate > $1.errorRate }
            .prefix(limit)
            .compactMap(\.letter.first)
    }
}
