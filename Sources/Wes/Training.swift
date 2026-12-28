import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

enum DrillMode: String, CaseIterable, Identifiable {
    case intervals = "Intervals", chords = "Chord quality", match = "Match pitch", fret = "Fretboard"
    var id: String { rawValue }
    var detail: String {
        switch self {
        case .intervals: return "Identify the distance between two ascending notes."
        case .chords: return "Listen for the character of a three-note chord."
        case .match: return "Hear a reference, then find it on your guitar."
        case .fret: return "Play a root and the requested interval on your guitar."
        }
    }
}

enum IntervalLevel: String, CaseIterable, Identifiable {
    case beginner = "Beginner", intermediate = "Intermediate", all = "All intervals"
    var id: String { rawValue }
    var pool: [Interval] {
        switch self {
        case .beginner: return Interval.all.filter { [2, 4, 5, 7, 12].contains($0.semitones) }
        case .intermediate: return Interval.all.filter { $0.semitones != 6 && $0.semitones != 11 }
        case .all: return Interval.all
        }
    }
}

struct Question {
    let notes: [Int]
    let choices: [String]
    let answer: String
    let arpeggiate: Bool
}

@MainActor
final class Training: ObservableObject {
    @Published var mode: DrillMode = .intervals { didSet { if mode != oldValue { next() } } }
    @Published var level: IntervalLevel = .beginner { didSet { if level != oldValue { next() } } }
    @Published var question: Question = .init(notes: [60, 67], choices: [], answer: "", arpeggiate: true)
    @Published var selection: String?
    @Published var correct: Int
    @Published var attempts: Int
    @Published var matched = false
    private var matchStart: Date?

    init() {
        correct = UserDefaults.standard.integer(forKey: "trainingCorrect")
        attempts = UserDefaults.standard.integer(forKey: "trainingAttempts")
        next()
    }
    func next() {
        selection = nil
        matched = false
        matchStart = nil
        let root = Int.random(in: 48...62)
        switch mode {
        case .intervals:
            let target = level.pool.randomElement()!
            let others = level.pool.filter { $0.id != target.id }.shuffled().prefix(3)
            question = Question(notes: [root, root + target.semitones],
                choices: ([target.name] + others.map(\.name)).shuffled(), answer: target.name, arpeggiate: true)
        case .chords:
            let qualities = [("Major", [0,4,7]), ("Minor", [0,3,7]), ("Diminished", [0,3,6]), ("Augmented", [0,4,8])]
            let target = qualities.randomElement()!
            question = Question(notes: target.1.map { root + $0 }, choices: qualities.map { $0.0 }.shuffled(),
                answer: target.0, arpeggiate: false)
        case .match, .fret:
            let note = Int.random(in: 48...67)
            question = Question(notes: [note], choices: [], answer: Music.name(note), arpeggiate: false)
        }
    }
    func answer(_ choice: String) {
        guard selection == nil, mode != .match else { return }
        selection = choice
        record(correct: choice == question.answer)
    }
    func observe(_ pitch: Pitch?, tolerance:Double = 20) {
        guard mode == .match, !matched, let pitch, pitch.midi == question.notes.first,
              abs(pitch.cents) <= tolerance else { matchStart = nil; return }
        if let start = matchStart {
            if Date().timeIntervalSince(start) >= 0.5 {
                matched = true
                record(correct: true)
            }
        } else { matchStart = Date() }
    }
    func resetStatistics() {
        correct = 0
        attempts = 0
        UserDefaults.standard.removeObject(forKey:"trainingCorrect")
        UserDefaults.standard.removeObject(forKey:"trainingAttempts")
    }
    private func record(correct success: Bool) {
        attempts += 1
        if success { correct += 1 }
        UserDefaults.standard.set(attempts, forKey: "trainingAttempts")
        UserDefaults.standard.set(correct, forKey: "trainingCorrect")
    }
}

@MainActor
final class ChordPractice: ObservableObject {
    @Published var chord: Chord = Chord.all[0] { didSet { step = 0; lastAdvance = .distantPast } }
    @Published var step = 0
    private var lastAdvance = Date.distantPast
    var strings: [(index: Int, midi: Int)] {
        zip(GuitarTuning.all[0].notes.indices, GuitarTuning.all[0].notes).compactMap { index, note in
            chord.frets[index] < 0 ? nil : (index, note + chord.frets[index])
        }
    }
    func reset() { step = 0; lastAdvance = .distantPast }
    func observe(_ pitch: Pitch?) {
        guard step < strings.count, let pitch, pitch.midi == strings[step].midi,
              abs(pitch.cents) <= 25, Date().timeIntervalSince(lastAdvance) > 0.35 else { return }
        step += 1
        lastAdvance = Date()
    }
}
