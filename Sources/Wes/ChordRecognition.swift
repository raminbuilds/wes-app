import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct ChordRecognitionView: View {
    @ObservedObject var input: GuitarInput
    @Binding var setup: Bool
    @State private var listening = false
    @State private var frozen: ChordAnalysis?
    var result: ChordAnalysis? { frozen ?? input.chordAnalysis }
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                Eyebrow(text: "Live harmony")
                Text("Chord identifier").font(.system(size: 25, weight: .semibold, design: .rounded))
                Text("Strum or sustain a clean voicing. The strongest pitch peaks are matched against chord formulas and the lowest detected note is used for inversions.")
                    .foregroundStyle(Palette.muted)
                HStack {
                    Button(listening ? "Stop listening" : "Listen to guitar") {
                        listening.toggle()
                        input.enableChordRecognition(listening)
                        frozen = nil
                        if listening && !input.running { input.start() }
                    }.buttonStyle(ActionStyle(prominent: true))
                    Button("Audio setup") { setup = true }.buttonStyle(ActionStyle())
                    Button(frozen == nil ? "Freeze result" : "Resume live") {
                        frozen = frozen == nil ? input.chordAnalysis : nil
                    }.buttonStyle(ActionStyle()).disabled(result == nil)
                }
                if let result, let best = result.candidates.first {
                    HStack(spacing: 12) {
                        Text(best.name).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Palette.gold)
                        Text(result.confidence).font(.callout).padding(.horizontal,10).padding(.vertical,5)
                            .background(Palette.raised,in:Capsule())
                    }
                    Text("Detected notes  " + result.notes.map { note in
                            let cents = Int((result.cents[note] ?? 0).rounded())
                            return "\(Music.name(note)) \(cents >= 0 ? "+" : "")\(cents)¢"
                        }.joined(separator: " · "))
                        .font(.system(size: 13, design: .monospaced))
                    Text("Bass  " + Music.name(result.notes[0]))
                        .font(.system(size: 13)).foregroundStyle(Palette.muted)
                    if result.candidates.count > 1 {
                        Text("Other interpretations  " + result.candidates.dropFirst().map(\.name).joined(separator: " · "))
                            .font(.system(size: 13)).foregroundStyle(Palette.muted)
                    }
                } else if listening {
                    Text("Waiting for two or more clear notes…").foregroundStyle(Palette.amber)
                }
                Text("Omitted roots, shared pitch classes and guitar overtones can make a name ambiguous. Check the detected notes and alternate names.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                if !input.message.isEmpty { Text(input.message).foregroundStyle(Palette.amber) }
            }
        }
        .onChange(of:input.running) { active in
            if !active { listening = false; input.enableChordRecognition(false) }
        }
        .onDisappear { listening = false; input.enableChordRecognition(false) }
    }
}
