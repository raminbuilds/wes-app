import Foundation

public enum Music {
    public static let names = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    public static func name(_ midi: Int, octave: Bool = true) -> String {
        let pitch = names[((midi % 12) + 12) % 12]
        return octave ? "\(pitch)\(Int(floor(Double(midi) / 12)) - 1)" : pitch
    }
    // Spell a chord degree using its diatonic letter where possible.
    public static func chordToneName(root: Int, semitones: Int, degreeOverride: Int? = nil) -> String {
        let roots = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
        let letters = ["C","D","E","F","G","A","B"], naturals = [0,2,4,5,7,9,11]
        let pc = ((root % 12) + 12) % 12
        let rootLetter = roots[pc].prefix(1)
        let index = letters.firstIndex(of: String(rootLetter)) ?? 0
        let degrees = [0:0, 1:1, 2:1, 3:2, 4:2, 5:3, 6:3, 7:4, 8:4, 9:5, 10:6, 11:6,
                       12:0, 13:1, 14:1, 15:1, 16:2, 17:3, 18:3, 19:4, 20:5, 21:5, 22:6, 23:6]
        let degree = degreeOverride ?? degrees[semitones] ?? 0
        let target = (index+degree)%7
        let pitch = (pc+semitones+120)%12
        let accidental = (pitch-naturals[target]+18)%12-6
        let mark = accidental > 0 ? String(repeating: "♯", count: accidental) : String(repeating: "♭", count: -accidental)
        return letters[target]+mark
    }
    public static func frequency(_ midi: Int, reference: Double = 440) -> Double {
        reference * pow(2, Double(midi - 69) / 12)
    }
    public static func pitch(_ frequency: Double, reference: Double = 440) -> Pitch? {
        guard frequency > 0, frequency.isFinite, reference > 0 else { return nil }
        let value = 69 + 12 * log2(frequency / reference)
        guard value.isFinite, value > -1000, value < 1000 else { return nil }
        let midi = Int(value.rounded())
        return Pitch(midi: midi, cents: (value - Double(midi)) * 100, frequency: frequency)
    }
}

public struct Pitch: Equatable, Sendable {
    public let midi: Int
    public let cents: Double
    public let frequency: Double
    public init(midi: Int, cents: Double, frequency: Double) {
        self.midi = midi; self.cents = cents; self.frequency = frequency
    }
}

public struct GuitarTuning: Identifiable, Hashable, Sendable {
    public let name: String
    public let notes: [Int]
    public var id: String { name }
    public static let all = [
        GuitarTuning(name: "Standard", notes: [40, 45, 50, 55, 59, 64]),
        GuitarTuning(name: "Drop D", notes: [38, 45, 50, 55, 59, 64]),
        GuitarTuning(name: "E♭ standard", notes: [39, 44, 49, 54, 58, 63]),
        GuitarTuning(name: "D standard", notes: [38, 43, 48, 53, 57, 62]),
        GuitarTuning(name: "Open G", notes: [38, 43, 47, 50, 55, 59])
    ]
}

// YIN's cumulative mean normalized difference, with parabolic period refinement.
public enum PitchDetector {
    public static func detect(_ input: [Float], sampleRate: Double) -> Double? {
        guard sampleRate >= 8000, input.count >= 1024 else { return nil }
        // Reduce computation while retaining the guitar's fundamental range.
        let factor = max(1, Int(sampleRate / 12000))
        let rate = sampleRate / Double(factor)
        var samples = [Float]()
        samples.reserveCapacity(input.count / factor)
        var i = 0
        while i + factor <= input.count {
            var sum: Float = 0
            for j in 0..<factor { sum += input[i+j] }
            samples.append(sum / Float(factor))
            i += factor
        }
        let energy = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count)
        guard energy > 0.00000001 else { return nil }
        let minLag = max(2, Int(rate / 1400))
        let maxLag = min(Int(rate / 55), samples.count / 2 - 1)
        guard maxLag > minLag else { return nil }
        let window = samples.count - maxLag
        var difference = [Float](repeating: 1, count: maxLag + 1)
        var running: Float = 0
        for lag in 1...maxLag {
            var d: Float = 0
            for j in 0..<window {
                let delta = samples[j] - samples[j + lag]
                d += delta * delta
            }
            running += d
            difference[lag] = running > 0 ? d * Float(lag) / running : 1
        }
        var lag = minLag
        while lag < maxLag {
            if difference[lag] < 0.15 {
                while lag + 1 <= maxLag && difference[lag + 1] < difference[lag] { lag += 1 }
                guard difference[lag] < 0.25 else { return nil }
                let refined: Double
                if lag > 1 && lag < maxLag {
                    let a = Double(difference[lag-1]), b = Double(difference[lag]), c = Double(difference[lag+1])
                    let denominator = a - 2*b + c
                    refined = Double(lag) + (abs(denominator) > 1e-9 ? max(-1, min(1, 0.5 * (a-c) / denominator)) : 0)
                } else { refined = Double(lag) }
                return rate / refined
            }
            lag += 1
        }
        return nil
    }
}

public struct Chord: Identifiable, Sendable {
    public let name: String
    public let quality: String
    // Low E to high E. -1 means muted, 0 means open.
    public let frets: [Int]
    public let fingers: [Int]
    public let tip: String
    public var id: String { name }
    public var midiNotes: [Int] {
        zip(GuitarTuning.all[0].notes, frets).compactMap { $1 < 0 ? nil : $0 + $1 }
    }
    public static let all: [Chord] = [
        Chord(name: "C", quality: "Major", frets: [-1,3,2,0,1,0], fingers: [0,3,2,0,1,0], tip: "Mute the low E. Curve your index finger onto the B string."),
        Chord(name: "A", quality: "Major", frets: [-1,0,2,2,2,0], fingers: [0,0,1,2,3,0], tip: "Cluster three fingers at the second fret. Let the high E ring."),
        Chord(name: "G", quality: "Major", frets: [3,2,0,0,0,3], fingers: [2,1,0,0,0,3], tip: "Reach the outer strings and keep the middle strings open."),
        Chord(name: "E", quality: "Major", frets: [0,2,2,1,0,0], fingers: [0,2,3,1,0,0], tip: "Keep the low E open. Arch your index onto the G string."),
        Chord(name: "D", quality: "Major", frets: [-1,-1,0,2,3,2], fingers: [0,0,0,1,3,2], tip: "Start your strum on the open D string."),
        Chord(name: "Am", quality: "Minor", frets: [-1,0,2,2,1,0], fingers: [0,0,2,3,1,0], tip: "Start on the A string. Keep the high E open."),
        Chord(name: "Em", quality: "Minor", frets: [0,2,2,0,0,0], fingers: [0,2,3,0,0,0], tip: "Fret the A and D strings together at the second fret."),
        Chord(name: "Dm", quality: "Minor", frets: [-1,-1,0,2,3,1], fingers: [0,0,0,2,3,1], tip: "Place your index on the first fret of the high E."),
        Chord(name: "E7", quality: "Dominant 7", frets: [0,2,0,1,0,0], fingers: [0,2,0,1,0,0], tip: "Leave the D string open for the seventh."),
        Chord(name: "A7", quality: "Dominant 7", frets: [-1,0,2,0,2,0], fingers: [0,0,1,0,2,0], tip: "Keep the G string open between your fretted notes."),
        Chord(name: "F", quality: "Major · barre", frets: [1,3,3,2,1,1], fingers: [1,3,4,2,1,1], tip: "Barre the first fret with your index. Roll slightly onto its edge."),
        Chord(name: "Bm", quality: "Minor · barre", frets: [-1,2,4,4,3,2], fingers: [0,1,3,4,2,1], tip: "Barre from the A string at fret two. Keep the low E muted.")
    ]
}

public struct Interval: Identifiable, Sendable {
    public let semitones: Int
    public let name: String
    public var id: Int { semitones }
    public static let all: [Interval] = [
        .init(semitones: 1, name: "Minor 2nd"), .init(semitones: 2, name: "Major 2nd"),
        .init(semitones: 3, name: "Minor 3rd"), .init(semitones: 4, name: "Major 3rd"),
        .init(semitones: 5, name: "Perfect 4th"), .init(semitones: 6, name: "Tritone"),
        .init(semitones: 7, name: "Perfect 5th"), .init(semitones: 8, name: "Minor 6th"),
        .init(semitones: 9, name: "Major 6th"), .init(semitones: 10, name: "Minor 7th"),
        .init(semitones: 11, name: "Major 7th"), .init(semitones: 12, name: "Octave")
    ]
}
