import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

@MainActor
final class FretDrill: ObservableObject {
    @Published var interval = 7 { didSet { next() } }
    @Published var ascending = true { didSet { next() } }
    @Published var listenMode = false { didSet { next() } }
    @Published var showBoard = true
    @Published private(set) var root = 55
    @Published private(set) var roundInterval = 7
    @Published private(set) var up = true
    @Published private(set) var step = 0
    @Published private(set) var completed = 0
    @Published private(set) var active = false
    @Published private(set) var round = 0
    @Published var reveal = false
    private var candidate: Int?
    private var since: Date?
    var target: Int { root + (up ? roundInterval : -roundInterval) }
    var name: String { Interval.all.first { $0.semitones == roundInterval }?.name ?? "" }
    init() { next() }
    func next() {
        let previousTarget = target
        up = listenMode ? Bool.random() : ascending
        roundInterval = listenMode ? ([2,3,4,5,7,9,10,12].randomElement() ?? 7) : interval
        repeat { root = Int.random(in: up ? 48...64 : 52...67) } while root == previousTarget
        step = 0; active = false; reveal = false; candidate = nil; since = nil
        round += 1
    }
    func begin() { step = 0; candidate = nil; since = nil; active = true }
    func stop() { active = false; candidate = nil; since = nil }
    func resetStatistics() { completed = 0 }
    func observe(_ pitch: Pitch?, tolerance: Double = 25) {
        guard active, step < 2, let pitch, abs(pitch.cents) <= tolerance,
              pitch.midi == (step == 0 ? root : target) else {
            candidate = nil; since = nil; return
        }
        if candidate != pitch.midi { candidate = pitch.midi; since = Date(); return }
        if let since, Date().timeIntervalSince(since) >= 0.15 {
            step += 1; candidate = nil; self.since = nil
            if step == 2 {
                completed += 1
                next()
                active = true
            }
        }
    }
}

struct Fretboard: View {
    var highlighted: Set<Int> = []
    var showNames = false
    var lastFret = 12
    var onlyString: Int? = nil
    var naturalOnly = false
    var markedRoot: Int? = nil
    var spellings: [Int:String] = [:]
    var body: some View {
        GeometryReader { geo in
            let labelWidth: CGFloat = 28
            let cell = (geo.size.width - labelWidth) / CGFloat(lastFret + 1)
            let row = geo.size.height / 6
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Palette.bg)
                ForEach(0...lastFret, id: \.self) { fret in
                    if fret > 0 {
                        Rectangle().fill(Palette.muted.opacity(fret == 1 ? 0.8 : 0.3))
                            .frame(width: fret == 1 ? 3 : 1, height: geo.size.height)
                            .offset(x: labelWidth + CGFloat(fret)*cell)
                    }
                }
                ForEach(0..<6) { rowIndex in
                    let string = 5 - rowIndex
                    let open = GuitarTuning.all[0].notes[string]
                    let y = (CGFloat(rowIndex) + 0.5)*row
                    Rectangle().fill(Palette.muted.opacity(0.55))
                        .frame(width: geo.size.width-labelWidth, height: 0.8 + CGFloat(rowIndex)*0.22)
                        .offset(x: labelWidth, y: y)
                    Text(["e","B","G","D","A","E"][rowIndex])
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.muted).position(x: labelWidth/2, y: y)
                    ForEach(0...lastFret, id: \.self) { fret in
                        let midi = open + fret
                        let x = labelWidth + (CGFloat(fret)+0.5)*cell
                        let allowed = onlyString == nil || onlyString == string
                        let natural = [0,2,4,5,7,9,11].contains(midi % 12)
                        if allowed && (highlighted.contains(midi) || (showNames && (!naturalOnly || natural))) {
                            Circle().fill(highlighted.contains(midi) ? (markedRoot == nil || markedRoot == midi%12 ? Palette.gold : Palette.ink) : Palette.line)
                                .frame(width: min(cell*0.85, row*0.85), height: min(cell*0.85, row*0.85))
                                .overlay(Text(spellings[midi%12] ?? Music.name(midi, octave: false))
                                    .font(.system(size: min(10, cell*0.32), weight: .bold))
                                    .foregroundStyle(highlighted.contains(midi) ? Palette.bg : Palette.ink))
                                .position(x: x, y: y)
                        }
                    }
                }
            }
        }.frame(height: 180)
        HStack(spacing: 0) {
            Color.clear.frame(width: 28, height: 1)
            ForEach(0...lastFret, id: \.self) { fret in
                Text(fret == 0 ? "O" : "\(fret)")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

struct FretTrainingView: View {
    @ObservedObject var drill: FretDrill
    @ObservedObject var input: GuitarInput
    @ObservedObject var tones: TonePlayer
    @Binding var setup: Bool
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow(text: "Play the interval")
                Picker("Exercise", selection: $drill.listenMode) {
                    Text("Named interval").tag(false)
                    Text("Listen & play").tag(true)
                }.pickerStyle(.segmented)
                if !drill.listenMode {
                    HStack {
                        Picker("Interval", selection: $drill.interval) {
                            ForEach(Interval.all) { Text($0.name).tag($0.semitones) }
                        }
                        Picker("Direction", selection: $drill.ascending) {
                            Text("Up").tag(true); Text("Down").tag(false)
                        }
                    }
                    Text("Root \(Music.name(drill.root)) · \(drill.name) \(drill.up ? "up" : "down")")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                } else {
                    Text("Listen, then play both notes in order.")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                    Toggle("Show fretboard guide", isOn: $drill.showBoard)
                }
                Text(drill.step == 0 ? "1. Play the first note." : "2. Play the second note.")
                    .foregroundStyle(Palette.ink)
                if !drill.listenMode || drill.showBoard {
                    Fretboard(highlighted: Set([drill.root] + (drill.reveal ? [drill.target] : [])))
                }
                HStack {
                    Button(drill.listenMode ? "Play example" : "Hear interval") {
                        tones.play([drill.root, drill.target], arpeggiate: true, reference: input.reference)
                    }.buttonStyle(ActionStyle())
                    Button(drill.reveal ? "\(Music.name(drill.target)) · \(drill.name)" : "Reveal answer") {
                        drill.reveal = true
                    }.buttonStyle(ActionStyle())
                    Button("New question") {
                        let wasActive = drill.active
                        drill.next()
                        if wasActive { drill.begin() }
                    }.buttonStyle(ActionStyle())
                }
                HStack {
                    Button(drill.active ? "Stop drill" : "Start drill") {
                        if drill.active { drill.stop() }
                        else {
                            drill.begin()
                            if !input.running { input.start() }
                            if drill.listenMode { playExample() }
                        }
                    }.buttonStyle(ActionStyle(prominent: true))
                    Text("\(drill.completed) intervals this session").font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                if let pitch = input.pitch {
                    Text("Detected \(Music.name(pitch.midi)) · \(Int(pitch.cents.rounded())) cents")
                        .font(.system(size: 13, design: .monospaced)).foregroundStyle(Palette.gold)
                }
                Text("Play single notes within ±\(Int(input.tolerance)) cents. Correct notes advance automatically. Use headphones when listening to examples.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                if !input.message.isEmpty {
                    Text(input.message).foregroundStyle(Palette.amber)
                    Button("Audio setup") { setup = true }.buttonStyle(ActionStyle())
                }
            }
        }
        .onChange(of: drill.round) { _ in
            if drill.active && drill.listenMode { playExample() }
        }
    }
    private func playExample() {
        tones.play([drill.root, drill.target], arpeggiate: true, reference: input.reference)
    }
}
