import Foundation

public struct ChordFormula: Sendable {
    public let suffix: String
    public let tones: [Int]
    // Characteristic tones distinguish extensions even when the fifth is omitted.
    public let defining: [Int]
    public init(_ suffix: String, _ tones: [Int], _ defining: [Int]) {
        self.suffix = suffix; self.tones = tones; self.defining = defining
    }
    public static let all: [ChordFormula] = [
        .init("", [0,4,7], [0,4]), .init("m", [0,3,7], [0,3]),
        .init("dim", [0,3,6], [0,3,6]), .init("+", [0,4,8], [0,4,8]),
        .init("sus4", [0,5,7], [0,5]), .init("7sus4", [0,5,7,10], [0,5,10]),
        .init("6", [0,4,7,9], [0,4,9]), .init("m6", [0,3,7,9], [0,3,9]),
        .init("7", [0,4,7,10], [0,4,10]), .init("maj7", [0,4,7,11], [0,4,11]),
        .init("m7", [0,3,7,10], [0,3,10]), .init("m7♭5", [0,3,6,10], [0,3,6,10]),
        .init("dim7", [0,3,6,9], [0,3,6,9]), .init("7♯5", [0,4,8,10], [0,4,8,10]),
        .init("7♭5", [0,4,6,10], [0,4,6,10]),
        .init("9", [0,4,7,10,14], [0,4,10,14]),
        .init("maj9", [0,4,7,11,14], [0,4,11,14]),
        .init("m9", [0,3,7,10,14], [0,3,10,14]),
        .init("11", [0,4,7,10,14,17], [0,4,10,17]),
        .init("m11", [0,3,7,10,14,17], [0,3,10,17]),
        .init("13", [0,4,7,10,14,21], [0,4,10,21]),
        .init("maj13", [0,4,7,11,14,21], [0,4,11,21]),
        .init("13♯11", [0,4,7,10,14,18,21], [0,4,10,18,21]),
        .init("13♭9", [0,4,7,10,13,21], [0,4,10,13,21]),
        .init("7♭13", [0,4,7,10,20], [0,4,10,20]),
        .init("7♭9♭13", [0,4,7,10,13,20], [0,4,10,13,20]),
        .init("7♯9♭13", [0,4,7,10,15,20], [0,4,10,15,20]),
        .init("13sus4", [0,5,7,10,14,21], [0,5,10,21]),
        .init("7♭9", [0,4,7,10,13], [0,4,10,13]),
        .init("7♯9", [0,4,7,10,15], [0,4,10,15]),
        .init("7♯11", [0,4,7,10,18], [0,4,10,18]),
        .init("9♯11", [0,4,7,10,14,18], [0,4,10,14,18]),
        .init("6/9", [0,4,7,9,14], [0,4,9,14]),
        .init("m6/9", [0,3,7,9,14], [0,3,9,14]),
        .init("9sus4", [0,5,7,10,14], [0,5,10,14]),
        .init("9♯5", [0,4,8,10,14], [0,4,8,10,14]),
        .init("7♯5♭9", [0,4,8,10,13], [0,4,8,10,13]),
        .init("7♯5♯9", [0,4,8,10,15], [0,4,8,10,15]),
        .init("7♯9♯11♭13", [0,4,7,10,15,18,20], [0,4,10,15,18,20])
    ]
    public static func named(_ suffix: String) -> ChordFormula {
        all.first { $0.suffix == suffix } ?? all[0]
    }
}

public struct ChordCandidate: Equatable, Sendable {
    public let root: Int
    public let suffix: String
    public let bass: Int
    public let score: Double
    public var name: String {
        let base = Music.name(60 + root, octave: false) + suffix
        guard bass != root else { return base }
        let relative = (bass-root+12)%12
        let tone = ChordFormula.named(suffix).tones.first { $0%12 == relative }
        let spelling = tone.map { Music.chordToneName(root: root, semitones: $0) }
            ?? Music.name(60+bass, octave: false)
        return base + "/" + spelling
    }
}

public struct ChordAnalysis: Equatable, Sendable {
    public let notes: [Int]
    public let cents: [Int: Double]
    public let candidates: [ChordCandidate]
    /// A description of the evidence, not a calibrated probability.
    public var confidence: String {
        guard let best = candidates.first else { return "Unclear" }
        let pcs = Set(notes.map { ($0 - best.root + 120) % 12 })
        let formula = ChordFormula.named(best.suffix)
        if pcs.count < 3 || !Set(formula.defining.map { $0 % 12 }).isSubset(of: pcs) {
            return "Partial voicing"
        }
        if !pcs.isSubset(of: Set(formula.tones.map { $0 % 12 })) ||
            candidates.dropFirst().first.map({ best.score - $0.score < 0.85 }) == true {
            return "Several close matches"
        }
        return "Strong match"
    }
}

// Windowed FFT and interpolated spectral peaks. Harmonic suppression removes
// likely overtones before matching chord formulas. Results remain hypotheses.
public enum ChordDetector {
    public static func detect(_ input: [Float], sampleRate: Double, reference: Double = 440) -> ChordAnalysis? {
        let n = 8192
        guard input.count >= n, sampleRate >= 8000 else { return nil }
        var re = [Double](repeating: 0, count: n), im = re
        let start = input.count - n
        for i in 0..<n { re[i] = Double(input[start+i]) * (0.5 - 0.5*cos(2 * .pi * Double(i) / Double(n-1))) }
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var len = 2
        while len <= n {
            let angle = -2 * Double.pi / Double(len)
            let wr0 = cos(angle), wi0 = sin(angle)
            for base in stride(from: 0, to: n, by: len) {
                var wr = 1.0, wi = 0.0
                for k in 0..<(len/2) {
                    let a = base+k, b = a+len/2
                    let tr = wr*re[b] - wi*im[b], ti = wr*im[b] + wi*re[b]
                    re[b] = re[a]-tr; im[b] = im[a]-ti
                    re[a] += tr; im[a] += ti
                    let next = wr*wr0-wi*wi0
                    wi = wr*wi0+wi*wr0; wr = next
                }
            }
            len <<= 1
        }
        let mag = (0..<(n/2)).map { hypot(re[$0], im[$0]) }
        let bin = sampleRate / Double(n)
        let lo = max(2, Int(65/bin)), hi = min(n/2-2, Int(1500/bin))
        guard hi > lo, let peak = mag[lo...hi].max(), peak > 0.05 else { return nil }
        var peaks: [(frequency: Double, amplitude: Double, midi: Int)] = []
        for i in lo...hi where mag[i] >= peak*0.065 && mag[i] > mag[i-1] && mag[i] >= mag[i+1] {
            let a = log(max(1e-12,mag[i-1])), b = log(max(1e-12,mag[i])), c = log(max(1e-12,mag[i+1]))
            let den = a-2*b+c
            let delta = abs(den) > 1e-9 ? max(-0.5,min(0.5,0.5*(a-c)/den)) : 0
            let f = (Double(i)+delta)*bin
            if let p = Music.pitch(f, reference: reference), (38...88).contains(p.midi), abs(p.cents) < 38 {
                peaks.append((f,mag[i],p.midi))
            }
        }
        var fundamentals: [(frequency: Double, amplitude: Double, midi: Int)] = []
        for p in peaks {
            let overtone = fundamentals.contains { lower in
                let ratio = p.frequency/lower.frequency
                let harmonic = ratio.rounded()
                return harmonic >= 2 && harmonic <= 5 &&
                    abs(1200*log2(ratio/harmonic)) < 27 && p.amplitude < lower.amplitude*1.15
            }
            if !overtone { fundamentals.append(p) }
        }
        let notes = Array(Set(fundamentals.map(\.midi))).sorted()
        guard notes.count >= 2 else { return nil }
        let bass = notes[0] % 12
        let pcs = Set(notes.map { $0 % 12 })
        var matches: [ChordCandidate] = []
        for root in 0..<12 {
            let relative = Set(pcs.map { ($0-root+12)%12 })
            for formula in ChordFormula.all {
                let allowed = Set(formula.tones.map { $0%12 })
                let required = Set(formula.defining.map { $0%12 })
                let missing = required.subtracting(relative).count
                let extra = relative.subtracting(allowed).count
                let hits = relative.intersection(allowed).count
                guard hits >= 2 else { continue }
                // An altered pitch above the octave suggests a b13; a pitch
                // in the fifth register suggests #5. Both names remain candidates.
                let rootNote = notes.first { $0 % 12 == root }
                let highFlatThirteen = rootNote.map { r in notes.contains(r+20) } ?? false
                let lowSharpFive = rootNote.map { r in notes.contains(r+8) } ?? false
                let registerBonus: Double = formula.suffix.contains("♭13") && highFlatThirteen ? 0.7
                    : formula.suffix.contains("♯5") && lowSharpFive ? 0.4 : 0
                let score = registerBonus + Double(hits)*2 - Double(missing)*2.8 - Double(extra)*2.6
                    - Double(allowed.subtracting(relative).count)*0.16
                    + (root == bass ? 0.6 : 0) + (relative.contains(0) ? 0.35 : 0)
                matches.append(.init(root: root, suffix: formula.suffix, bass: bass, score: score))
            }
        }
        matches.sort { $0.score == $1.score ? $0.name < $1.name : $0.score > $1.score }
        var cents: [Int: Double] = [:]
        for fundamental in fundamentals {
            if let pitch = Music.pitch(fundamental.frequency, reference: reference) { cents[pitch.midi] = pitch.cents }
        }
        return .init(notes: notes, cents: cents, candidates: Array(matches.prefix(4)))
    }
}
