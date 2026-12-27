import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

enum WorkspaceTab: String, CaseIterable, Identifiable {
    case lab = "Guitar lab", wes = "Wes Montgomery", lock = "Jazz lock-in", standards = "Learn standards"
    var id: String { rawValue }
    case metro = "Metronome", syllabus = "Syllabus", notes = "Notes"
}

enum LabSection: String, CaseIterable {
    case tuner = "Tuner", ear = "Ear trainer", chords = "Chords", identify = "Identify chord"
}
enum WesSection: String, CaseIterable {
    case bebop = "Lines", octaves = "Octaves", shapes = "Voicings", changes = "Comping", tone = "Tone"
}

struct WorkspaceView: View {
    let tab: WorkspaceTab
    @Binding var lab: LabSection
    @Binding var wes: WesSection
    @ObservedObject var input: GuitarInput
    @ObservedObject var tones: TonePlayer
    @ObservedObject var training: Training
    @ObservedObject var practice: ChordPractice
    @ObservedObject var fret: FretDrill
    @ObservedObject var sequence: NoteSequence
    @ObservedObject var clock: JazzClock
    @ObservedObject var library: PhraseLibrary
    @Binding var setup: Bool
    var body: some View {
        switch tab {
        case .lab:
            VStack(alignment: .leading, spacing: 18) {
                switch lab {
                case .tuner: TunerView(input: input, tones: tones, setup: $setup)
                case .ear: EarView(input: input, tones: tones, training: training, fret: fret, setup: $setup)
                case .chords: ChordView(input: input, tones: tones, practice: practice, setup: $setup)
                case .identify: ChordRecognitionView(input: input, setup: $setup)
                }
            }.onChange(of: lab) { _ in tones.stop(); sequence.stop() }
        case .wes:
            Workshop(wes:$wes,input:input,tones:tones,sequence:sequence,clock:clock,library:library,setup:$setup)
        case .standards, .notes, .metro: EmptyView()
        case .syllabus: SyllabusPage()
        case .lock:
            LockInView(input:input,setup:$setup)
        }
    }
}
