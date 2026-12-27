import SwiftUI
import AudioToolbox
import UniformTypeIdentifiers
import AppKit

struct MidiStep: Codable {
    let beat: Double
    let length: Double
    let note: Int
}

struct ImportedPhrase: Codable, Identifiable {
    var id = UUID()
    let title: String
    let steps: [MidiStep]
    var bars: Int { max(1, Int(ceil(((steps.last?.beat ?? 0) + 1)/4))) }
    func excerpt(from bar: Int) -> [MidiStep] {
        let start = Double(bar*4)
        return steps.filter { $0.beat >= start && $0.beat < start+16 }.map {
            MidiStep(beat: $0.beat-start, length: min($0.length, start+16-$0.beat), note: $0.note)
        }
    }
}

@MainActor
final class PhraseLibrary: ObservableObject {
    @Published private(set) var phrases: [ImportedPhrase] = []
    @Published var error: String?
    private let key = "importedPracticePhrasesV2"
    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ImportedPhrase].self, from: data) { phrases = saved }
    }
    func importMIDI() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "mid"), UTType(filenameExtension: "midi")].compactMap { $0 }
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let notes = try readNotes(url)
            guard !notes.isEmpty else { error = "No playable melody notes found in this MIDI file."; return }
            phrases.append(ImportedPhrase(title: url.deletingPathExtension().lastPathComponent, steps: notes))
            save()
            error = nil
        } catch { self.error = error.localizedDescription }
    }
    func remove(_ id: UUID) { phrases.removeAll { $0.id == id }; save() }
    private func save() {
        if let data = try? JSONEncoder().encode(phrases) { UserDefaults.standard.set(data, forKey: key) }
    }
    private func readNotes(_ url: URL) throws -> [MidiStep] {
        let tracks = try HeadFiles.tracks(url)
        let best = (tracks.max { $0.count < $1.count } ?? []).filter { (40...88).contains($0.note) }.map { MidiStep(beat:$0.beat,length:$0.length,note:$0.note) }
        var result: [MidiStep] = []
        var lastTime = -Double.infinity
        let origin = best.map(\.beat).min() ?? 0
        let barOrigin = floor(origin/4)*4
        for event in best.sorted(by: { $0.beat == $1.beat ? $0.note > $1.note : $0.beat < $1.beat }) {
            if abs(event.beat-lastTime) > 0.0001 {
                result.append(MidiStep(beat: max(0, event.beat-barOrigin), length: event.length, note: event.note))
                lastTime = event.beat
            }
        }
        return result
    }
}
