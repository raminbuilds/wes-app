import Foundation

public struct StandardEvent: Codable, Hashable, Sendable {
    public let b: Int
    public let r: Int
    public let q: String
    public let s: Int?
    public init(_ beat: Int, _ root: Int, _ quality: String, bass: Int? = nil) {
        b = beat; r = root; q = quality; s = bass
    }
    public var formula: ChordFormula { ChordFormula.named(q) }
    public func label(_ shift: Int = 0) -> String {
        let chord = Music.name(60+r+shift, octave: false) + q
        guard let s, s != r else { return chord }
        return chord + "/" + Music.name(60+s+shift, octave: false)
    }
    public func spelled(_ tone: Int, _ shift: Int) -> String {
        let degree = tone == 6 ? 4 : (tone == 9 && q == "dim7" ? 6 : nil)
        return Music.chordToneName(root: r+shift, semitones: tone, degreeOverride: degree)
    }
}

public struct StandardChart: Identifiable, Codable, Sendable {
    public var id: String { title }
    public let title: String
    public let bars: Int
    public let events: [StandardEvent]
    public init(title: String, bars: Int, events: [StandardEvent]) {
        self.title = title; self.bars = bars; self.events = events
    }
    public var valid: Bool {
        guard (1...512).contains(bars), (1...200).contains(title.count),
              (1...bars*4).contains(events.count) else { return false }
        var last = -1
        for e in events {
            guard e.b > last, e.b < bars*4, (0..<12).contains(e.r), (0..<12).contains(e.s ?? 0),
                  ChordFormula.all.contains(where: { $0.suffix == e.q }) else { return false }
            last = e.b
        }
        return true
    }
    public func index(at beat: Int) -> Int {
        var low = 0, high = events.count
        while low < high {
            let mid = (low+high)/2
            if events[mid].b <= beat { low = mid+1 } else { high = mid }
        }
        return max(0,low-1)
    }
    public func chord(_ beat: Int) -> StandardEvent { events[index(at: beat)] }
    public static var studies: [StandardChart] {
        let items: [(String,JazzProgression)] = [("Midnight Turnaround", .turnaround), ("After Hours · Blues", .blues),
            ("The Long Way Home · ABAC", .form), ("Two, Five, One", .iiVI)]
        return items.map { name, progression in
            let events = progression.bars.enumerated().map { StandardEvent($0.offset*4, $0.element.root, $0.element.quality.rawValue) }
            return StandardChart(title: name, bars: progression.bars.count, events: events)
        }
    }
}

public enum BandPart: Int, CaseIterable, Identifiable, Sendable {
    case piano, guitar, bass, horn, drums
    public var id: Int { rawValue }
    public var patches: [(name: String, program: UInt8)] {
        switch self {
        case .piano: return [("Grand piano",0), ("Electric piano",4), ("Bright piano",1)]
        case .guitar: return [("Jazz guitar",26), ("Clean guitar",27)]
        case .bass: return [("Double bass",32), ("Fretless bass",35), ("Finger bass",33)]
        case .horn: return [("Trumpet",56), ("Muted trumpet",59), ("Tenor sax",66), ("Alto sax",65), ("Jazz guitar",26), ("Grand piano",0), ("Flute",73), ("Clarinet",71)]
        case .drums: return [("Jazz drums",32), ("Brush kit",40), ("Room kit",8), ("Standard drums",0)]
        }
    }
    public var pan: Float { [-0.23,0.29,0,0.09,-0.06][rawValue] }
    public var trim: Float { [0.68,0.68,0.85,0.42,0.69][rawValue] }
}

public struct ChannelStrip: Codable, Equatable, Sendable {
    public var patch: Int = 0
    public var level: Double
    public var muted: Bool = false
    public var solo: Bool = false
    public init(_ level: Double, muted: Bool = false) { self.level = level; self.muted = muted }
}

public struct Mix: Codable, Equatable, Sendable {
    public var strips = [ChannelStrip(0.78), ChannelStrip(0.64), ChannelStrip(0.84),
                         ChannelStrip(0.55), ChannelStrip(0.69)]
    public var room = 0.15
    public var master = 0.76
    public init() {}
    public var valid: Bool {
        strips.count == BandPart.allCases.count && (0...1).contains(master) && (0...1).contains(room)
            && BandPart.allCases.allSatisfy { part in
                let s = strips[part.id]
                return part.patches.indices.contains(s.patch) && (0...1).contains(s.level)
            }
    }
    public func audible(_ part: BandPart) -> Bool {
        let strip = strips[part.id]
        return !strip.muted && (strip.solo || !strips.contains(where: \.solo))
    }
    public func gain(_ part: BandPart) -> Float {
        audible(part) ? Float(strips[part.id].level)*part.trim : 0
    }
    public mutating func voices(_ parts: [BandPart]) {
        for p in BandPart.allCases { strips[p.id].muted = !parts.contains(p); strips[p.id].solo = false }
    }
}

public enum Groove: String, CaseIterable, Identifiable, Sendable {
    public var defaultKit:Int {
        switch self {
        case .ballad: return 1
        case .swing: return 0
        case .bossa,.straight: return 3
        }
    }
    case swing = "Swing", bossa = "Bossa nova", ballad = "Ballad", straight = "Straight"
    public var id: String { rawValue }
}

public struct HeadNote: Codable, Sendable, Equatable {
    public let beat, length: Double
    public let note: Int
    public let velocity: Int
    /// Permit tiny MIDI note-off timing differences, but never a sustained second voice.
    public static func isMelody(_ notes:[HeadNote]) -> Bool {
        !notes.isEmpty && zip(notes, notes.dropFirst()).allSatisfy { a,b in
            b.beat - a.beat > 0.015 && a.beat + a.length <= b.beat + 0.015
        }
    }
    public init(_ beat:Double,_ length:Double,_ note:Int,_ velocity:Int = 72) {
        self.beat = beat; self.length = length; self.note = note; self.velocity = velocity
    }
}

extension StandardChart {
    public var studyHead: [HeadNote] {
        guard let index = Self.studies.firstIndex(where: { $0.title == title && $0.events == events && $0.bars == bars }) else { return [] }
        // Original ear studies. A returns verbatim, while B and C have different contours.
        let patterns = [[1,2,3,2],[0,1,2],[3,2,1,0],[1,0,2],[2,1,0,1],[0,2,1],[1,3,2,1],[2,0]]
        var notes = [HeadNote]()
        for bar in 0..<bars {
            let event = chord(bar*4)
            let section = bar/8 == 2 ? 0 : bar/8
            let degrees = patterns[(bar+index+section*3)%8]
            let rhythm = degrees.count == 4 ? [0.0,0.66,1.5,2.67] : degrees.count == 3 ? [0.0,1.67,2.0] : [0.0,2.0]
            for (j,d) in degrees.enumerated() {
                var pitch = 60 + event.r + event.formula.tones[d]
                while pitch > 74 { pitch -= 12 }
                let length = j+1 < rhythm.count ? (rhythm[j+1]-rhythm[j])*0.86 : (bar%8 == 7 ? 1.2 : 0.81)
                notes.append(HeadNote(Double(4*bar)+rhythm[j],length,pitch,j == 0 ? 77 : 66))
            }
        }
        return notes
    }
}

public struct BandNote: Sendable {
    public init(_ part:BandPart,_ pitch:Int,_ start:Double,_ end:Double,_ velocity:Int) {
        self.init(part:part,pitch:pitch,start:start,end:end,velocity:velocity)
    }
    init(part:BandPart,pitch:Int,start:Double,end:Double,velocity:Int) {
        self.part=part; self.pitch=pitch; self.start=start; self.end=end; self.velocity=velocity
    }
    public let part: BandPart
    public let pitch: Int
    public let start: Double
    public let end: Double
    public let velocity: Int
}

public struct BandArrangement: Sendable {
    public let notes: [BandNote]
    public let length: Int
    public let pickup: Int
    public let tempo: Int
    public init(notes:[BandNote], length:Int, pickup:Int, tempo:Int) {
        self.notes = notes; self.length = length; self.pickup = pickup; self.tempo = tempo
    }
    public init(chart: StandardChart, bars: Range<Int>, shift: Int, groove: Groove, bpm: Int, countIn: Bool, melody: [HeadNote]? = nil) {
        precondition(!bars.isEmpty && bars.lowerBound >= 0 && bars.upperBound <= chart.bars && !chart.events.isEmpty)
        let duration = bars.count*4, lead = countIn ? 4 : 0
        var result: [BandNote] = []
        func add(_ part: BandPart, _ pitch: Int, _ start: Double, _ length: Double, _ velocity: Int) {
            let end = min(Double(duration)-0.006, start+length)
            guard start >= Double(-lead), end > start, (0...127).contains(pitch) else { return }
            result.append(.init(part: part, pitch: pitch, start: start+Double(lead), end: end+Double(lead),
                                velocity: max(1,min(120,velocity))))
        }
        if countIn {
            for i in 0..<4 { add(.drums, 37, Double(i-4), 0.14, i == 0 ? 104 : 80) }
        }
        func chord(_ i: Int) -> StandardEvent { chart.chord(bars.lowerBound*4 + i%duration) }
        func nearest(_ pc: Int, _ around: Int, _ range: ClosedRange<Int>) -> Int {
            let p = ((pc%12)+12)%12
            let n = around + (p-around+126)%12-6
            return n < range.lowerBound ? n+12 : (n > range.upperBound ? n-12 : n)
        }
        let swing = groove == .swing, bossa = groove == .bossa, soft = groove == .ballad
        var previousBass = 38
        var shapes: [StandardEvent:[Int]] = [:]
        var previousVoices = [53,58,62,67]
        let skip = max(0.565, min(0.69,0.705-Double(bpm-60)*0.00072))
        for i in 0..<duration {
            let beat = i%4, bar = (i/4 + bars.lowerBound)%8
            let e = chord(i), next = chord(i+1)
            let root = e.r+shift, tones = e.formula.tones
            let guide = tones.first(where: { [3,4,5].contains($0) }) ?? tones[1]
            let fifth = tones.first(where: { (6...8).contains($0) }) ?? 7
            let seventh = tones.first(where: { (9...11).contains($0) }) ?? fifth
            let t = Double(i), change = i == 0 || e.b == i+bars.lowerBound*4
            let edge = next.b != e.b || i == duration-1
            let bassPC = (e.s ?? e.r)+shift
            let nextBass = (next.s ?? next.r)+shift
            let accent = [3,-3,1,-2,0,2,-1,1][bar]
            let behind = 0.007 * Double((beat+bar)%3)
            let nextBeat = edge ? 1.0 : 2.0
            // Upright bass starts each change on its actual bass note. The inner beats
            // use chord tones and a short approach to the next change.
            let low: Int
            if change || beat == 0 { low = nearest(bassPC, 38, 29...48) }
            else if edge && swing {
                let target = nearest(nextBass,38,29...48)
                low = target + (previousBass < target ? -1 : 1)
            } else {
                let tone = beat == 2 ? fifth : (beat == 1 ? guide : (bar%2 == 0 ? guide : seventh))
                low = nearest(root+tone, previousBass, 29...49)
            }
            if change || swing || beat%2 == 0 {
                let len = swing ? (edge ? 0.78 : 0.94) : (bossa ? 1.29 : 1.85)
                add(.bass,low,t,min(len,nextBeat-0.025), (change ? 87 : 77)+accent)
                previousBass = low
            }
            if bossa && beat%2 == 1 && !change { add(.bass, previousBass,t+0.5,0.41,64+accent) }
            // Constrain the upper voices to a compact register and keep common tones.
            var colors = [guide,seventh]
            if let ext = tones.last, ext > 11 { colors.append(ext) }
            else { colors.append(seventh == fifth ? 0 : fifth) }
            if tones.count >= 6 && tones.contains(14) { colors.append(14) }
            var voices: [Int] = []
            for (idx,tone) in colors.enumerated() {
                let n = nearest(root+tone,previousVoices[idx],51...74)
                if !voices.contains(n) { voices.append(n) }
                previousVoices[idx] = n
            }
            voices.sort()
            if voices.count > 1, voices[1]-voices[0] < 3 { voices[0] += 12; voices.sort() }
            let id = StandardEvent(0,e.r,e.q,bass:e.s)
            if shapes[id] == nil {
                shapes[id] = CompShape.options(for:e,shift:shift).first?.notes ??
                    [nearest(bassPC,49,43...55),nearest(root+guide,58,53...64),nearest(root+seventh,63,57...69)].sorted()
            }
            let shape = shapes[id] ?? []
            if bossa {
                // Two bars of straight eighths. The bass carries the thumb pulse.
                // The fingers cross the bar line while piano answers in the gaps.
                let pulse = (bar%2)*8+beat*2
                for j in 0...1 {
                    let x = pulse+j, at = t+Double(j)*0.5
                    let available = (edge ? 1.0 : 2.0)-Double(j)*0.5-0.04
                    if [0,3,6,9,11,14].contains(x) {
                        let hold = (x == 9 || x == 14) ? 0.38 : 0.74
                        for (v,n) in shape.suffix(3).enumerated() {
                            add(.guitar,n,at+Double(v)*0.006,min(available,hold),(j == 1 ? 78 : 70)+accent-v)
                        }
                    }
                    if [0,5,8,13].contains(x) || (change && beat != 0 && j == 0) {
                        for (v,n) in voices.enumerated() {
                            add(.piano,n,at+0.012+Double(v)*0.004,min(available,j == 1 ? 0.35 : 0.68),54+accent+v)
                        }
                    }
                    add(.drums,82,at,0.18,j == 0 ? 42 : 55)
                    add(.drums,42,at,0.12,j == 0 ? 42 : 31)
                    if [0,3,6,10,13].contains(x) { add(.drums,37,at+0.008,0.16,78+accent) }
                    if [2,5,9,14].contains(x) { add(.drums,x == 5 || x == 14 ? 67 : 68,at,0.23,44+accent) }
                    if x == 12 { add(.drums,56,at,0.19,41) }
                    if [0,3,4,7].contains(x%8) { add(.drums,36,at,0.24,j == 0 ? 68 : 47) }
                }
                continue
            }
            let hit = change || (soft ? beat == 2 : swing ? (beat == 2 && bar%2 == 1) : beat == 2)
            let answers = [1, 3, 2, 1, 1, 3, 1, 2]
            let upbeat = swing && (beat == answers[bar] || (beat == 3 && bar%4 == 0))
            if hit || upbeat {
                let onset = hit ? 0 : skip
                let len = soft ? 1.61 : hit ? [0.72,0.43,0.83,0.55][bar%4] : 0.29
                for (v,n) in voices.enumerated() {
                    let delta = onset+behind+Double(v)*0.005
                    add(.piano,n,t+delta+0.008,min(nextBeat-delta-0.02,len), (hit ? 65 : 55)+accent+v)
                }
            }
            if change || (swing ? beat != 0 : beat%2 == 1) {
                let delay = soft && !change ? 0.12 : 0.016
                for (v,n) in shape.enumerated() {
                    let delta = delay+Double(v)*0.014
                    let pulse = swing ? [0.31,0.36,0.25,0.32][beat] : 0.39
                    add(.guitar,n,t+delta,soft ? 0.78 : pulse,59+(beat%2)*8+accent-v*2)
                }
            }
            if soft {
                // Brush kit swirls across the head, with a soft tap on two and four.
                add(.drums,40,t,0.98,beat%2 == 0 ? 41 : 35)
                if beat%2 == 1 {
                    add(.drums,38,t+0.015,0.28,44+accent)
                    add(.drums,44,t,0.20,42)
                } else { add(.drums,36,t,0.26,32) }
                if beat == 3 { add(.drums,39,t+0.65,0.3,38) }
                continue
            }
            // Timekeeping and subtle fills. All note times use the sequencer clock.
            if swing {
                add(.drums,51,t,0.2,beat%2 == 0 ? 61+accent : 72+accent)
                if beat%2 == 1 {
                    add(.drums,51,t+skip,0.14,43+accent)
                    add(.drums,44,t,0.1,69)
                } else { add(.drums,36,t,0.19,34+accent) }
                if beat == 1 && bar%4 == 2 { add(.drums,38,t+0.01,0.17,48) }
                if beat == 3 && bar%2 == 1 { add(.drums,38,t+skip,0.1,bar == 7 ? 64 : 44) }
                if bar == 7 && beat == 2 { add(.drums,38,t+skip,0.12,39) }
            } else {
                add(.drums,42,t,0.21,56+accent)
                add(.drums,42,t+0.5,0.13,42)
                add(.drums,beat%2 == 0 ? 36 : 38,t,0.2,beat%2 == 0 ? 66 : 72)
            }
        }
        let lower = Double(bars.lowerBound*4), upper = lower+Double(duration)
        for n in melody ?? chart.studyHead {
            let a = max(lower,n.beat), b = min(upper,n.beat+n.length)
            if b > a { add(.horn,n.note+shift,a-lower,b-a,n.velocity) }
        }
        notes = result; length = duration; pickup = lead; tempo = max(40,min(300,bpm))
    }
}

// A playable reduction on four neighbouring strings. Look for the sounding bass,
// a guide tone, the seventh and one characteristic colour before doubling notes.
public struct CompShape: Sendable {
    public let frets: [Int]
    public var first: Int { frets.filter { $0 > 0 }.min() ?? 1 }
    public var notes: [Int] { zip(GuitarTuning.all[0].notes,frets).compactMap { $1 < 0 ? nil : $0+$1 } }
    public static func options(for event: StandardEvent, shift: Int) -> [CompShape] {
        let tuning = GuitarTuning.all[0].notes
        let target = (event.r+shift+120)%12
        let bass = ((event.s ?? event.r)+shift+120)%12
        let allowed = Set(event.formula.tones.map { ($0+target)%12 })
        let required = Set(event.formula.defining.map { ($0+target)%12 })
        var choices: [(Int,[Int])] = []
        for low in 0...2 {
            let n = (bass+120-tuning[low])%12
            let rootFret = n == 0 ? 12 : n
            var strings = [Int](repeating:-1,count:6)
            strings[low] = rootFret
            func search(_ s:Int,_ pitches:Set<Int>) {
                if s == 6 {
                    let used = strings.filter { $0 > 0 }
                    guard (3...4).contains(used.count),pitches.count >= 3 else { return }
                    let spread = used.max()!-used.min()!
                    guard spread <= 4 else { return }
                    let gaps = strings.lastIndex(where: { $0 > 0 })!-low+1-used.count
                    let missing = required.subtracting(pitches).count
                    let score = missing*55 + spread*5 + gaps*3 + used.count + abs(rootFret-6)
                    choices.append((score,strings))
                    return
                }
                strings[s] = -1; search(s+1,pitches)
                for fret in max(1,rootFret-3)...(rootFret+3) {
                    let pc = (tuning[s]+fret)%12
                    if !allowed.contains(pc) || pitches.contains(pc) { continue }
                    strings[s] = fret; search(s+1,pitches.union([pc]))
                }
                strings[s] = -1
            }
            search(low+1,[bass])
        }
        return choices.sorted { $0.0 == $1.0 ? $0.1.lexicographicallyPrecedes($1.1) : $0.0 < $1.0 }
            .prefix(6).map { CompShape(frets:$0.1) }
    }
}
