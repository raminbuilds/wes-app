import Foundation

public enum JazzQuality: String, CaseIterable, Identifiable, Sendable {
    case major7 = "maj7", minor7 = "m7", dominant7 = "7", halfDim = "m7♭5", dim7 = "dim7"
    case major9 = "maj9", minor9 = "m9", dominant9 = "9"
    case major11 = "maj11", minor11 = "m11", dominant11 = "11"
    case major13 = "maj13", minor13 = "m13", dominant13 = "13"
    public var id: String { rawValue }
    public var tones: [Int] {
        switch self {
        case .major7: return [0,4,7,11]
        case .minor7: return [0,3,7,10]
        case .dominant7: return [0,4,7,10]
        case .halfDim: return [0,3,6,10]
        case .dim7: return [0,3,6,9]
        case .major9: return [0,4,7,11,14]
        case .minor9: return [0,3,7,10,14]
        case .dominant9: return [0,4,7,10,14]
        case .major11: return [0,4,7,11,14,17]
        case .minor11: return [0,3,7,10,14,17]
        case .dominant11: return [0,4,7,10,14,17]
        case .major13: return [0,4,7,11,14,21]
        case .minor13: return [0,3,7,10,14,21]
        case .dominant13: return [0,4,7,10,14,21]
        }
    }
    public var required: [Int] {
        switch self {
        case .halfDim, .dim7: return tones
        case .major7, .minor7, .dominant7: return [0, tones[1], tones[3]]
        case .major11, .dominant11: return [0, tones[3], tones.last!] // omit 3rd to avoid the 3/11 clash
        default: return [0, tones[1], tones[3], tones.last!]
        }
    }
    public var note: String {
        switch self {
        case .halfDim: return "Minor third, diminished fifth and minor seventh."
        case .dim7: return "A stack of minor thirds. The seventh sounds like a sixth."
        case .major11, .dominant11: return "The compact voicing omits the third to leave room for the 11th."
        default: return "The fifth may be omitted in compact shapes. Listen for the third and seventh."
        }
    }
}

public struct JazzShape: Sendable {
    public let frets: [Int]
    public let root: Int
    public var notes: [Int] {
        zip(GuitarTuning.all[0].notes, frets).compactMap { $1 < 0 ? nil : $0 + $1 }
    }
    public var firstFret: Int { max(1, frets.filter { $0 > 0 }.min() ?? 1) }
}

public enum JazzVoicings {
    // Bass string is zero-based in low-E-to-high-E order. All shapes are movable.
    public static func shapes(root: Int, quality: JazzQuality, bassString: Int, shell: Bool = false) -> [JazzShape] {
        guard (0...11).contains(root), (0...1).contains(bassString) else { return [] }
        let open = GuitarTuning.all[0].notes
        let offset = (root - open[bassString] % 12 + 12) % 12
        let bassFret = offset == 0 ? 12 : offset
        let allowed = Set(quality.tones.map { (root + $0) % 12 })
        let required = Set(quality.required.map { (root + $0) % 12 })
        let low = max(1, bassFret - 4), high = min(21, bassFret + 4)
        var frets = Array(repeating: -1, count: 6)
        frets[bassString] = bassFret
        var candidates: [([Int], Int)] = []
        func search(_ string: Int) {
            if string == 6 {
                let played = frets.indices.filter { frets[$0] > 0 }
                guard played.count >= required.count, played.count <= (shell ? required.count : 5) else { return }
                let pcs = Set(played.map { (open[$0] + frets[$0]) % 12 })
                guard required.isSubset(of: pcs) else { return }
                let values = played.map { frets[$0] }
                let spread = (values.max() ?? 0) - (values.min() ?? 0)
                guard spread <= 4 else { return }
                let gaps = (played.last! - played.first! + 1) - played.count
                let score = spread * 4 + gaps * 3 + (played.count - required.count) * 2
                    + values.reduce(0) { $0 + abs($1 - bassFret) }
                candidates.append((frets, score))
                return
            }
            frets[string] = -1
            search(string + 1)
            for fret in low...high where allowed.contains((open[string] + fret) % 12) {
                frets[string] = fret
                search(string + 1)
            }
            frets[string] = -1
        }
        search(bassString + 1)
        return candidates.sorted { a, b in a.1 == b.1 ? a.0.lexicographicallyPrecedes(b.0) : a.1 < b.1 }
            .prefix(5).map { JazzShape(frets: $0.0, root: root) }
    }
}

public struct JazzBar: Sendable {
    public let root: Int
    public let quality: JazzQuality
    public init(_ root: Int, _ quality: JazzQuality) { self.root = root; self.quality = quality }
    public func label(in key: Int) -> String { Music.name((key + root) % 12 + 60, octave: false) + quality.rawValue }
}

public enum JazzProgression: String, CaseIterable, Identifiable, Sendable {
    case iiVI = "ii–V–I", turnaround = "Turnaround", blues = "12-bar blues", form = "32-bar ABAC study"
    public var id: String { rawValue }
    public var bars: [JazzBar] {
        switch self {
        case .iiVI: return [.init(2,.minor7), .init(7,.dominant7), .init(0,.major7), .init(0,.major7)]
        case .turnaround: return [.init(0,.major7), .init(9,.dominant7), .init(2,.minor7), .init(7,.dominant7)]
        case .blues:
            return [.init(0,.dominant7),.init(5,.dominant7),.init(0,.dominant7),.init(0,.dominant7),
                    .init(5,.dominant7),.init(5,.dominant7),.init(0,.dominant7),.init(9,.dominant7),
                    .init(2,.minor7),.init(7,.dominant7),.init(0,.dominant7),.init(7,.dominant7)]
        case .form:
            let a = [JazzBar(0,.major7), .init(9,.minor7), .init(2,.minor7), .init(7,.dominant7),
                     .init(0,.major7), .init(5,.major7), .init(2,.minor7), .init(7,.dominant7)]
            let b = [JazzBar(5,.major7), .init(5,.minor7), .init(4,.minor7), .init(9,.dominant7),
                     .init(2,.minor7), .init(7,.dominant7), .init(0,.major7), .init(7,.dominant7)]
            let c = Array(a.prefix(6)) + [JazzBar(2,.minor7), .init(0,.major7)]
            return a + b + a + c
        }
    }
}

public struct BebopStudy: Identifiable, Sendable {
    public let name: String
    // Semitone offsets from the tonic, one bar per array. Original studies.
    public let bars: [[Int]]
    public var id: String { name }
    public static let all = [
        BebopStudy(name: "Guide-tone descent", bars: [[9,12,16,14,12,9,5,2],[11,14,17,16,14,13,11,7],[12,16,19,23,21,19,16,12]]),
        BebopStudy(name: "Chromatic enclosure", bars: [[5,7,9,12,11,12,9,5],[11,12,10,11,14,17,16,14],[16,15,17,16,19,14,12,12]]),
        BebopStudy(name: "Triad pairs", bars: [[2,5,9,7,11,14,12,9],[7,11,14,17,16,12,11,7],[12,16,19,14,17,21,19,12]]),
        BebopStudy(name: "Delayed resolution", bars: [[12,9,5,7,9,12,14,12],[17,16,14,11,10,11,14,17],[19,17,16,14,15,16,12,12]])
    ]
}
