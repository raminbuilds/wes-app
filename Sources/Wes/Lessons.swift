import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct EarView: View {
    @ObservedObject var input: GuitarInput
    @ObservedObject var tones: TonePlayer
    @ObservedObject var training: Training
    @ObservedObject var fret: FretDrill
    @Binding var setup: Bool
    @State private var hint = false
    @State private var resetStats = false
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionHeading(index: "02 / Listening practice", title: "Ear trainer", subtitle: "Build recognition through short, repeatable listening drills.")
            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    Eyebrow(text: "Exercise")
                    Picker("Exercise", selection: $training.mode) {
                        ForEach(DrillMode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                    Text(training.mode.detail).font(.system(size: 13)).foregroundStyle(Palette.muted)
                    if training.mode == .fret || training.mode == .match {
                        Stepper("Pitch tolerance  ±\(Int(input.tolerance)) cents", value:$input.tolerance, in:5...45, step:5)
                        if tones.demonstrating {
                            Label("Listen first. Scoring resumes after the example.", systemImage:"ear")
                                .foregroundStyle(Palette.gold)
                        }
                    }
                    if training.mode == .intervals {
                        Picker("Difficulty", selection: $training.level) {
                            ForEach(IntervalLevel.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                }
            }
            if training.mode == .fret {
                FretTrainingView(drill: fret, input: input, tones: tones, setup: $setup)
            } else {
            Panel {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Eyebrow(text: "Listening room")
                        Spacer()
                        Text("\(training.attempts) attempts").font(.system(size: 11, design: .monospaced)).foregroundStyle(Palette.muted)
                    }
                    HStack(spacing: 18) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16).fill(Palette.gold.opacity(0.12))
                            Image(systemName: "waveform").font(.system(size: 31, weight: .medium)).foregroundStyle(Palette.gold)
                        }.frame(width: 70, height: 70)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(training.mode == .match ? "Find the note" : "What do you hear?")
                                .font(.system(size: 23, weight: .semibold, design: .rounded))
                            Text(training.mode == .match ? "Play the reference, then match it on guitar." : "Play the example and choose an answer.")
                                .font(.system(size: 13)).foregroundStyle(Palette.muted)
                        }
                    }
                    Button {
                        tones.play(training.question.notes, arpeggiate: training.question.arpeggiate, reference: input.reference)
                    } label: { Label("Play example", systemImage: "speaker.wave.2.fill") }
                        .buttonStyle(ActionStyle(prominent: true))
                    if training.mode == .match {
                        HStack {
                            Button(input.reconnecting ? "Cancel reconnect" : input.running ? "Stop input" : "Start guitar input") {
                                if input.running || input.reconnecting { input.stop() } else { input.start() }
                            }.buttonStyle(ActionStyle())
                            Button(hint || training.matched ? "Note: \(training.question.answer)" : "Reveal note") { hint = true }
                                .buttonStyle(ActionStyle())
                        }
                        if training.matched {
                            Label("Matched! Nice work.", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.gold)
                        } else if input.running {
                            Text(input.pitch.map { "Listening · \(Music.name($0.midi))" } ?? "Listening for your guitar…")
                                .font(.system(size: 13, design: .monospaced)).foregroundStyle(Palette.muted)
                        }
                        Text("Hold the matching note for half a second. Use headphones to keep the reference out of the input.")
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                            ForEach(training.question.choices, id: \.self) { choice in
                                Button { training.answer(choice) } label: {
                                    Text(choice).frame(maxWidth: .infinity)
                                }.buttonStyle(AnswerStyle(color: answerColor(choice)))
                            }
                        }
                        if let selection = training.selection {
                            Text(selection == training.question.answer ? "Correct!" : "The answer was \(training.question.answer).")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(selection == training.question.answer ? Palette.gold : Palette.amber)
                        }
                    }
                    if training.mode == .match ? training.matched : training.selection != nil {
                        Button("Next example") { hint = false; training.next() }.buttonStyle(ActionStyle(prominent: true))
                    }
                }
            }
            Panel {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Eyebrow(text: "All-time results")
                        Text("\(training.correct) correct / \(training.attempts) attempts")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                        Text("Saved on this Mac across launches.")
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Button("Reset results") { resetStats = true }
                        .buttonStyle(ActionStyle())
                        .confirmationDialog("Clear all ear training results on this Mac?", isPresented:$resetStats) {
                            Button("Clear results",role:.destructive) {
                                training.resetStatistics()
                                fret.resetStatistics()
                            }
                        }
                    Text(training.attempts == 0 ? "—" : "\(Int((100 * Double(training.correct) / Double(training.attempts)).rounded()))%")
                        .font(.system(size: 29, weight: .semibold, design: .rounded)).foregroundStyle(Palette.gold)
                }
            }
            }
            if !input.message.isEmpty {
                Text(input.message).font(.system(size: 12)).foregroundStyle(Palette.amber)
                Button("Audio setup") { setup = true }.buttonStyle(ActionStyle())
            }
        }
        .onChange(of: training.mode) { _ in hint = false; tones.stop(); fret.stop() }
        .onChange(of: training.level) { _ in tones.stop() }
    }
    private func answerColor(_ choice: String) -> Color {
        guard let selected = training.selection else { return Palette.line }
        if choice == training.question.answer { return Palette.gold.opacity(0.3) }
        if choice == selected { return Palette.amber.opacity(0.3) }
        return Palette.line
    }
}

struct AnswerStyle: ButtonStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .padding(13).background(color, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct ChordView: View {
    @ObservedObject var input: GuitarInput
    @ObservedObject var tones: TonePlayer
    @ObservedObject var practice: ChordPractice
    @Binding var setup: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionHeading(index: "03 / Fretboard lessons", title: "Chord studio", subtitle: "Learn open shapes and barres, hear them, then practice each string.")
            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    Eyebrow(text: "Chord library · standard tuning")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(Chord.all) { chord in
                            Button { tones.stop(); practice.chord = chord } label: {
                                Text(chord.name).font(.system(size: 15, weight: .bold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .foregroundStyle(practice.chord.id == chord.id ? Palette.bg : Palette.ink)
                                    .background(practice.chord.id == chord.id ? Palette.gold : Palette.line, in: RoundedRectangle(cornerRadius: 9))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Eyebrow(text: practice.chord.quality)
                            Text("\(practice.chord.name) chord").font(.system(size: 28, weight: .semibold, design: .rounded))
                        }
                        Spacer()
                    }
                    FretDiagram(chord: practice.chord)
                        .frame(maxWidth: 300).frame(maxWidth: .infinity)
                    Text("Numbers show fingers: 1 index, 2 middle, 3 ring, 4 little. ○ open · × mute.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    Text(practice.chord.tip).font(.system(size: 14))
                    HStack {
                        Button { tones.play(practice.chord.midiNotes, reference: input.reference) } label: {
                            Label("Hear chord", systemImage: "speaker.wave.2")
                        }.buttonStyle(ActionStyle(prominent: true))
                        Button("Arpeggiate") { tones.play(practice.chord.midiNotes, arpeggiate: true, reference: input.reference) }
                            .buttonStyle(ActionStyle())
                    }
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "Guided practice")
                    if practice.step < practice.strings.count {
                        let next = practice.strings[practice.step]
                        Text("Play string \(6-next.index) · \(Music.name(next.midi))")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                        Text("Fret \(practice.chord.frets[next.index] == 0 ? "open" : String(practice.chord.frets[next.index])). Pick one string at a time.")
                            .font(.system(size: 13)).foregroundStyle(Palette.muted)
                    } else {
                        Label("All strings complete", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.gold)
                    }
                    HStack(spacing: 5) {
                        ForEach(0..<practice.strings.count, id: \.self) { i in
                            Capsule().fill(i < practice.step ? Palette.gold : Palette.line).frame(height: 5)
                        }
                    }
                    HStack {
                        Button(input.running ? "Stop input" : "Start guitar input") {
                            if input.running { input.stop() } else { input.start() }
                        }.buttonStyle(ActionStyle(prominent: true))
                        Button("Reset") { practice.reset() }.buttonStyle(ActionStyle())
                    }
                    Text("Pitch checks confirm each note. Use the diagram to check the string and fingering.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    if !input.message.isEmpty {
                        Text(input.message).font(.system(size: 12)).foregroundStyle(Palette.amber)
                        Button("Audio setup") { setup = true }.buttonStyle(ActionStyle())
                    }
                }
            }
        }
    }
}
