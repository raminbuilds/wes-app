import SwiftUI
import AVFoundation
#if canImport(MusicCore)
import MusicCore
#endif

struct SoundEvent {
    enum Kind { case pluck, bass, click, softClick, short, ghost, slide, hammer }
    let beat: Double
    let length: Double
    let note: Int
    let gain: Float
    var kind: Kind = .pluck
}

enum Articulation: String, CaseIterable, Identifiable {
    case legato = "Legato", staccato = "Staccato", ghost = "Ghost notes", slide = "Slides", hammer = "Hammer-ons"
    var id: String { rawValue }
}

enum BandStyle: String, CaseIterable, Identifiable {
    case twoFour = "Beats 2 & 4", quarter = "Quarter pulse", charleston = "Charleston", band = "Jazz trio"
    case swing = "Swing eighths", straight = "Straight eighths", offbeat = "Offbeat accents", response = "Call & response"
    var id: String { rawValue }
}

@MainActor
final class JazzClock: ObservableObject {
    @Published var bpm = 110.0 { didSet { if playing && bpm != oldValue { stop() } } }
    @Published var style: BandStyle = .band { didSet { if playing && style != oldValue { stop() } } }
    @Published var key = 0 { didSet { if playing && key != oldValue { stop() } } }
    @Published var dynamicArc = false { didSet { if playing && dynamicArc != oldValue { stop() } } }
    @Published var progression: JazzProgression = .iiVI { didSet { if playing && progression != oldValue { stop() } } }
    @Published private(set) var playing = false
    @Published private(set) var beat = 0.0
    @Published var error: String?
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var timer: Timer?
    private var started = 0.0
    private var total = 0.0
    private var looping = false
    private var playbackBPM = 110.0

    func toggle() {
        if playing { stop() } else { startBand() }
    }
    func startBand() {
        let bars = progression.bars
        var events: [SoundEvent] = []
        for (i, bar) in bars.enumerated() {
            let base = Double(i*4)
            for b in 0..<4 {
                if style == .quarter || style == .band || ((style == .twoFour || style == .charleston || style == .response) && b % 2 == 1) {
                    events.append(.init(beat: base+Double(b), length: 0.18, note: 0, gain: b % 2 == 1 ? 0.32 : 0.16,
                                        kind: b % 2 == 1 ? .click : .softClick))
                }
                if style == .swing || style == .straight || style == .offbeat {
                    events.append(.init(beat: base+Double(b), length: 0.13, note: 0, gain: style == .offbeat ? 0.12 : 0.25, kind: .softClick))
                    events.append(.init(beat: base+Double(b)+(style == .straight ? 0.5 : 0.67), length: 0.13,
                                        note: 0, gain: style == .offbeat && b % 2 == 1 ? 0.45 : 0.19, kind: .click))
                }
            }
            if style == .charleston || style == .band || (style == .response && i % 4 < 2) {
                let root = 48 + (key + bar.root) % 12
                let voices = [bar.quality.tones[1], bar.quality.tones[3], 14]
                let hits = style == .charleston ? [0.0, 1.67] : (i % 2 == 0 ? [0.0, 1.67, 3.0] : [0.67, 2.0])
                for hit in hits {
                    for tone in voices {
                        events.append(.init(beat: base+hit, length: 0.65, note: root+tone, gain: Float(0.12 * (dynamicArc ? [0.4, 0.7, 1.0, 0.55][i % 4] : 1))))
                    }
                }
            }
            if style == .band || style == .response {
                let root = 36 + (key + bar.root) % 12
                let next = 36 + (key + bars[(i+1) % bars.count].root) % 12
                let tones = bar.quality.tones
                let walk = [root, root+tones[1], root+7, next-1]
                for (b, n) in walk.enumerated() {
                    events.append(.init(beat: base+Double(b), length: 0.88, note: n, gain: Float(0.32 * (dynamicArc ? [0.4, 0.7, 1.0, 0.55][i % 4] : 1)), kind: .bass))
                }
            }
        }
        play(events, beats: Double(bars.count*4), bpm: bpm, loop: true)
    }
    var formMelody: [Int] {
        progression.bars.enumerated().flatMap { i, bar -> [Int] in
            let root = 48 + (key + bar.root) % 12
            let t = bar.quality.tones
            return (i % 8 == 7 ? [t[2], 0] : [t[1], t[2], t[3]]).map { root + 12 + $0 }
        }
    }
    func playFormMelody() {
        var events: [SoundEvent] = []
        for (i, bar) in progression.bars.enumerated() {
            let root = 60 + (key + bar.root) % 12
            let t = bar.quality.tones
            let notes = i % 8 == 7 ? [t[2], 0] : [t[1], t[2], t[3]]
            let starts = notes.count == 2 ? [0.0, 2.0] : [0.0, 1.5, 2.67]
            for (j, n) in notes.enumerated() {
                events.append(.init(beat: Double(i*4)+starts[j], length: j == notes.count-1 ? 0.95 : 0.7,
                                    note: root+n, gain: 0.5))
            }
        }
        play(events, beats: Double(progression.bars.count*4), bpm: bpm, loop: false)
    }
    func playStudy(_ study: BebopStudy, key: Int) {
        let events = study.bars.enumerated().flatMap { bar, notes in
            notes.enumerated().map { i, n in
                SoundEvent(beat: Double(bar*4) + Double(i/2) + (i % 2 == 0 ? 0 : 0.67),
                           length: i % 2 == 0 ? 0.62 : 0.29, note: 48+key+n, gain: 0.48)
            }
        }
        play(events, beats: Double(study.bars.count*4), bpm: bpm, loop: false)
    }
    func playArticulation(_ articulation: Articulation) {
        let notes = [55, 57, 59, 60, 59, 55]
        let beats = [0.0, 0.67, 1.0, 2.0, 2.67, 3.0]
        let kind: SoundEvent.Kind
        switch articulation {
        case .legato: kind = .pluck
        case .staccato: kind = .short
        case .ghost: kind = .ghost
        case .slide: kind = .slide
        case .hammer: kind = .hammer
        }
        let events = notes.enumerated().map { i, n in
            SoundEvent(beat: beats[i], length: articulation == .staccato ? 0.18 : 0.55, note: n,
                       gain: 0.46, kind: articulation == .ghost && i % 2 == 0 ? .ghost : kind)
        }
        play(events, beats: 8, bpm: bpm, loop: false)
    }
    func playMIDI(_ steps: [MidiStep]) {
        guard let last = steps.last else { return }
        let events = steps.map { SoundEvent(beat: $0.beat, length: $0.length, note: $0.note, gain: 0.5) }
        play(events, beats: min(16, ceil(last.beat + max(0.1, last.length))), bpm: bpm, loop: false)
    }
    func playNotes(_ notes: [Int]) {
        let events = notes.enumerated().map { i, n in
            SoundEvent(beat: Double(i), length: 0.85, note: n, gain: 0.5)
        }
        play(events, beats: Double(max(1, notes.count)), bpm: bpm, loop: false)
    }
    private func play(_ events: [SoundEvent], beats: Double, bpm: Double, loop: Bool) {
        stop()
        guard bpm > 0, beats > 0, beats <= 256 else { return }
        let rate = 44100.0
        let seconds = beats * 60 / bpm
        let frames = AVAudioFrameCount(seconds * rate)
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        data.initialize(repeating: 0, count: Int(frames))
        let reference = PracticeTuning.reference
        for event in events {
            let start = Int(event.beat * 60 / bpm * rate)
            let length = min(Int(event.length * 60 / bpm * rate), Int(frames)-start)
            guard start >= 0, length > 0 else { continue }
            let frequency = Music.frequency(event.note,reference:reference)
            for i in 0..<length {
                let t = Double(i)/rate
                let v: Double
                switch event.kind {
                case .click, .softClick:
                    let f = event.kind == .click ? 1550.0 : 950.0
                    v = sin(2 * .pi * f * t) * exp(-75*t)
                case .bass:
                    let p = 2 * .pi * frequency * t
                    v = (sin(p) + 0.35*sin(2*p) + 0.12*sin(3*p)) * exp(-5*t)
                case .pluck, .short, .ghost, .slide, .hammer:
                    let bend = event.kind == .slide ? -2 * max(0, 1-t/0.09) : 0
                    let f = frequency * pow(2, bend/12)
                    let p = 2 * .pi * f * t
                    let decay = event.kind == .short ? 25.0 : event.kind == .ghost ? 55.0 : 7.0
                    let strength = event.kind == .ghost ? 0.28 : 1.0
                    let attack = event.kind == .hammer ? min(1, t/0.018) : 1
                    v = (sin(p) + 0.32*sin(2*p)*exp(-2*t) + 0.13*sin(3*p)) * exp(-decay*t) * strength * attack
                }
                let envelope = min(1, t/0.003) * min(1, Double(length-i)/(rate*0.015))
                data[start+i] += Float(v * envelope) * event.gain
            }
        }
        do {
            let e = AVAudioEngine()
            let p = AVAudioPlayerNode()
            e.attach(p)
            e.connect(p, to: e.mainMixerNode, format: format)
            e.mainMixerNode.outputVolume = 0.75
            try e.start()
            p.scheduleBuffer(buffer, at: nil, options: loop ? [.loops] : [])
            p.play()
            engine = e; player = p
            self.looping = loop; total = beats; playbackBPM = bpm
            started = ProcessInfo.processInfo.systemUptime
            playing = true; error = nil
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch { self.error = error.localizedDescription }
    }
    private func tick() {
        let elapsed = (ProcessInfo.processInfo.systemUptime-started) * playbackBPM/60
        if !looping && elapsed >= total { stop(); return }
        beat = elapsed.truncatingRemainder(dividingBy: total)
    }
    func stop() {
        timer?.invalidate(); timer = nil
        player?.stop(); engine?.stop()
        player = nil; engine = nil
        playing = false; beat = 0
    }
}

@MainActor
final class NoteSequence: ObservableObject {
    @Published private(set) var notes: [Int] = []
    @Published private(set) var step = 0
    @Published private(set) var active = false
    @Published private(set) var lastTime: Double?
    private var candidate: Int?
    private var since: Date?
    private var started = Date()
    private var needsRelease = false
    var done: Bool { !notes.isEmpty && step == notes.count }
    func start(_ notes: [Int]) {
        self.notes = notes; step = 0; active = !notes.isEmpty
        candidate = nil; since = nil; needsRelease = false; lastTime = nil; started = Date()
    }
    func stop() { active = false; candidate = nil; since = nil }
    func observe(_ pitch: Pitch?) {
        guard active, step < notes.count else { return }
        if needsRelease {
            if pitch == nil || pitch?.midi != notes[step] { needsRelease = false }
            else { return }
        }
        guard let pitch, pitch.midi == notes[step], abs(pitch.cents) <= 25 else {
            candidate = nil; since = nil; return
        }
        if candidate != pitch.midi { candidate = pitch.midi; since = Date(); return }
        if let since, Date().timeIntervalSince(since) >= 0.15 {
            let previous = notes[step]
            step += 1
            candidate = nil; self.since = nil
            if step == notes.count {
                active = false; lastTime = Date().timeIntervalSince(started)
            } else { needsRelease = notes[step] == previous }
        }
    }
}
