import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct KeyPicker: View {
    @Binding var key: Int
    var body: some View {
        Picker("Key", selection: $key) {
            ForEach(0..<12) { k in Text(Music.name(60+k, octave: false)).tag(k) }
        }.frame(width: 150)
    }
}

struct JazzShapeDiagram: View {
    let shape: JazzShape
    var body: some View {
        GeometryReader { g in
            let left = g.size.width*0.18, width = g.size.width*0.72
            let top = g.size.height*0.12, height = g.size.height*0.76
            let dx = width/5, dy = height/5
            let base = shape.firstFret
            ZStack(alignment: .topLeading) {
                ForEach(0..<6) { s in
                    Rectangle().fill(Palette.muted.opacity(0.6)).frame(width: 1, height: height)
                        .offset(x: left+CGFloat(s)*dx, y: top)
                    let fret = shape.frets[s]
                    if fret < 0 {
                        Text("×").foregroundStyle(Palette.muted).position(x: left+CGFloat(s)*dx, y: top*0.45)
                    } else {
                        let root = (GuitarTuning.all[0].notes[s]+fret)%12 == shape.root
                        Circle().fill(root ? Palette.gold : Palette.ink)
                            .frame(width: min(dx*0.7,dy*0.72), height: min(dx*0.7,dy*0.72))
                            .overlay(Text(Music.name(GuitarTuning.all[0].notes[s]+fret, octave: false))
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.bg))
                            .position(x: left+CGFloat(s)*dx, y: top+(CGFloat(fret-base)+0.5)*dy)
                    }
                    Text(["E","A","D","G","B","e"][s]).font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted).position(x: left+CGFloat(s)*dx, y: top+height+g.size.height*0.07)
                }
                ForEach(0..<6) { f in
                    Rectangle().fill(Palette.muted.opacity(0.5)).frame(width: width, height: 1.5)
                        .offset(x: left, y: top+CGFloat(f)*dy)
                    if f < 5 {
                        Text("\(base+f)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Palette.muted)
                            .position(x: left*0.45, y: top+(CGFloat(f)+0.5)*dy)
                    }
                }
            }
        }.frame(height: 280)
    }
}

struct JazzShapesView: View {
    @ObservedObject var tones: TonePlayer
    @ObservedObject var input: GuitarInput
    @ObservedObject var sequence: NoteSequence
    @State private var root = 0
    @State private var quality: JazzQuality = .dominant7
    @State private var bass = 0
    @State private var shell = true
    @State private var shapes: [JazzShape] = []
    @State private var index = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    Eyebrow(text: "Movable voicings")
                    HStack {
                        KeyPicker(key: $root)
                        Picker("Quality", selection: $quality) {
                            ForEach(JazzQuality.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Root string", selection: $bass) {
                            Text("6 · E").tag(0); Text("5 · A").tag(1)
                        }.frame(width: 125)
                    }
                    Toggle("Compact shell voicing", isOn: $shell)
                    Text(quality.note).font(.system(size: 13)).foregroundStyle(Palette.muted)
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    if !shapes.isEmpty {
                        let shape = shapes[index]
                        HStack {
                            Text(Music.name(60+root, octave: false)+quality.rawValue)
                                .font(.system(size: 30, weight: .semibold, design: .rounded))
                            Spacer()
                            Button("Next shape") { index = (index+1)%shapes.count; sequence.stop() }.buttonStyle(ActionStyle())
                        }
                        JazzShapeDiagram(shape: shape).frame(maxWidth: 300).frame(maxWidth: .infinity)
                        Text("Frets E–A–D–G–B–e · " + shape.frets.map { $0 < 0 ? "×" : String($0) }.joined(separator: "  "))
                            .font(.system(size: 13, design: .monospaced))
                        Text("Shape \(index+1) of \(shapes.count) · Gold marks the root. Ivory marks the other notes.")
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        HStack {
                            Button("Hear voicing") { tones.play(shape.notes, reference: input.reference) }.buttonStyle(ActionStyle(prominent: true))
                            Button("Arpeggiate") { tones.play(shape.notes, arpeggiate: true, reference: input.reference) }.buttonStyle(ActionStyle())
                        }
                        SequenceControls(sequence: sequence, input: input, notes: shape.notes)
                    } else {
                        Text("No compact shape found for this combination. Try the other root string.")
                            .foregroundStyle(Palette.amber)
                    }
                }
            }
        }
        .onAppear { refresh() }
        .onChange(of: root) { _ in refresh() }
        .onChange(of: quality) { _ in refresh() }
        .onChange(of: bass) { _ in refresh() }
        .onChange(of: shell) { _ in refresh() }
    }
    private func refresh() { shapes = JazzVoicings.shapes(root: root, quality: quality, bassString: bass, shell: shell); index = 0; sequence.stop() }
}

struct SequenceControls: View {
    @ObservedObject var sequence: NoteSequence
    @ObservedObject var input: GuitarInput
    let notes: [Int]
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Button(sequence.active ? "Stop check" : "Check on guitar") {
                    if sequence.active { sequence.stop() }
                    else { sequence.start(notes); if !input.running { input.start() } }
                }.buttonStyle(ActionStyle())
                if sequence.notes == notes && sequence.done {
                    Label("Complete", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.gold)
                }
            }
            if sequence.active && sequence.notes == notes && sequence.step < notes.count {
                Text("Play \(Music.name(notes[sequence.step])) · \(sequence.step+1)/\(notes.count)")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.gold)
            }
            if !input.message.isEmpty { Text(input.message).font(.system(size: 12)).foregroundStyle(Palette.amber) }
        }
    }
}

struct ProgressionView: View {
    @ObservedObject var clock: JazzClock
    @ObservedObject var tones: TonePlayer
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow(text: "Changes & accompaniment")
                HStack {
                    KeyPicker(key: $clock.key)
                    Picker("Progression", selection: $clock.progression) {
                        ForEach(JazzProgression.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
                BandControls(clock: clock)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(Array(clock.progression.bars.enumerated()), id: \.offset) { i, bar in
                        let current = clock.playing && Int(clock.beat/4) == i
                        VStack(spacing: 4) {
                            Text("\(i+1)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
                            Text(bar.label(in: clock.key)).font(.system(size: 14, weight: .bold))
                        }.frame(maxWidth: .infinity).padding(8)
                            .background(current ? Palette.gold.opacity(0.25) : Palette.line.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                let chords = clock.progression.bars
                let active = chords[Int(clock.beat/4)%chords.count]
                let root = (active.root+clock.key)%12
                let shape = JazzVoicings.shapes(root:root,quality:active.quality,bassString:root >= 4 && root < 10 ? 0 : 1,shell:true).first
                if let shape {
                    HStack {
                        Text(active.label(in:clock.key)).font(.display(23)).foregroundStyle(Palette.gold)
                        Text(shape.frets.map{$0 < 0 ? "×" : String($0)}.joined(separator:"   ")).font(.code(15))
                        Spacer()
                        Button("Hear shell") { tones.play(shape.notes) }.buttonStyle(ActionStyle())
                    }
                }
                Text("Comp with the third and seventh, then move each voice to the nearest chord tone.")
                    .font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
        }
    }
}

struct BandControls: View {
    @ObservedObject var clock: JazzClock
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Pulse", selection: $clock.style) {
                ForEach(BandStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            HStack {
                Text("\(Int(clock.bpm)) BPM").font(.system(size: 13, design: .monospaced))
                Slider(value: $clock.bpm, in: 60...220, step: 1)
                Button(clock.playing ? "Stop" : "Start") { clock.toggle() }.buttonStyle(ActionStyle(prominent: true))
            }
            HStack(spacing: 8) {
                ForEach(0..<4) { b in
                    let on = clock.playing && Int(clock.beat)%4 == b
                    Text("\(b+1)").font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(on ? Palette.bg : Palette.muted)
                        .background(on ? Palette.gold : Palette.line, in: Circle())
                }
                if clock.playing { Text("Bar \(Int(clock.beat/4)+1)").font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted) }
            }
            Toggle("Shape a dynamic arc", isOn: $clock.dynamicArc)
                .font(.system(size: 12))
            Text("Changing the tempo, key or pulse stops playback.")
                .font(.system(size: 11)).foregroundStyle(Palette.muted)
            if let error = clock.error { Text(error).foregroundStyle(Palette.amber) }
        }
    }
}

struct BebopView: View {
    @ObservedObject var clock: JazzClock
    @ObservedObject var input: GuitarInput
    @ObservedObject var sequence: NoteSequence
    @ObservedObject var library: PhraseLibrary
    @State private var study = 0
    @State private var chunk = 0
    @State private var reveal = false
    @State private var imported: UUID?
    @State private var key = 0
    @State private var excerptBar = 0
    private var phrase: ImportedPhrase? { library.phrases.first { $0.id == imported } }
    private var excerpt: [MidiStep] { phrase?.excerpt(from: excerptBar) ?? [] }
    private var notes: [Int] {
        if imported != nil { return excerpt.map(\.note) }
        let bars = BebopStudy.all[study].bars
        return (chunk == 3 ? bars : [bars[chunk]]).flatMap { $0.map { 48+key+$0 } }
    }
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 15) {
                Eyebrow(text: "Bebop language")
                Picker("Study", selection: Binding(get: { imported?.uuidString ?? "study-\(study)" }, set: { value in
                    if value.hasPrefix("study-"), let i = Int(value.dropFirst(6)) { study = i; imported = nil }
                    else { imported = UUID(uuidString: value) }
                    excerptBar = 0; sequence.stop(); clock.stop()
                })) {
                    ForEach(BebopStudy.all.indices, id: \.self) { i in Text(BebopStudy.all[i].name).tag("study-\(i)") }
                    ForEach(library.phrases) { phrase in Text(phrase.title).tag(phrase.id.uuidString) }
                }
                KeyPicker(key: $key).disabled(imported != nil)
                if imported == nil {
                    Picker("Phrase",selection:$chunk) {
                        Text("ii  ·  minor").tag(0); Text("V  ·  dominant").tag(1); Text("I  ·  major").tag(2); Text("Full line").tag(3)
                    }.pickerStyle(.segmented)
                    HStack { Text("\(Int(clock.bpm)) BPM").font(.code(13)); Slider(value:$clock.bpm,in:60...180,step:1) }
                }
                if let phrase {
                    Stepper("Excerpt starts at bar \(excerptBar+1)", value: $excerptBar, in: 0...max(0, phrase.bars-1))
                        .onChange(of: excerptBar) { _ in sequence.stop(); clock.stop() }
                    Text("Up to four bars · original MIDI timing").font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Text(imported == nil ? "Original three-bar ii–V–I study. Listen, sing the phrase, then play it one note at a time." :
                        "Imported melody. Play each note in order. Repeated notes need a brief release.")
                    .font(.system(size: 13)).foregroundStyle(Palette.muted)
                HStack {
                    Button("Play study") {
                        if imported == nil && chunk == 3 { clock.playStudy(BebopStudy.all[study], key: key) }
                        else if imported == nil { clock.playMIDI(notes.enumerated().map { MidiStep(beat:Double($0.offset/2)+($0.offset%2 == 1 ? 0.64 : 0),length:0.29,note:$0.element) }) }
                        else { clock.playMIDI(excerpt) }
                    }.buttonStyle(ActionStyle(prominent: true))
                    Button("Stop") { clock.stop() }.buttonStyle(ActionStyle())
                }
                Toggle("Show notes and fretboard",isOn:$reveal)
                if reveal {
                Fretboard(highlighted: Set(notes))
                Text(notes.prefix(32).map { Music.name($0) }.joined(separator: "  ·  "))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted)
                }
                SequenceControls(sequence: sequence, input: input, notes: notes)
                Divider()
                Button("Import licensed MIDI phrase…") { library.importMIDI() }.buttonStyle(ActionStyle())
                Text("Import a melody you have permission to use. The most active MIDI track is used for pitch practice.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)

                if let imported {
                    Button("Remove imported phrase") { library.remove(imported); self.imported = nil; sequence.stop(); clock.stop() }
                        .buttonStyle(ActionStyle())
                }
                if let error = library.error { Text(error).foregroundStyle(Palette.amber) }
            }
        }.onChange(of:chunk) { _ in sequence.stop(); clock.stop() }
        .onChange(of:key) { _ in sequence.stop(); clock.stop() }
    }
}
