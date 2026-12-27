import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct Workshop:View {
    @Binding var wes:WesSection
    @ObservedObject var input:GuitarInput
    @ObservedObject var tones:TonePlayer
    @ObservedObject var sequence:NoteSequence
    @ObservedObject var clock:JazzClock
    @ObservedObject var library:PhraseLibrary
    @Binding var setup:Bool
    @AppStorage("workshop5") var checked=0
    @State private var identify = false
    var index:Int {WesSection.allCases.firstIndex(of:wes)!}
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            SectionHeading(index:"Jazz guitar workshop",title:"Wes Montgomery",subtitle:"Build a solo in layers. Start with a line, double it in octaves, then bring in chords.")
            HStack(spacing:7) {
                ForEach(WesSection.allCases,id:\.self) { part in
                    let i = WesSection.allCases.firstIndex(of:part)!
                    Button { wes=part } label: {
                        VStack(alignment:.leading,spacing:8) {
                            HStack {
                                Image(systemName:["music.note","arrow.up.right","guitars","metronome","dial.medium"][i])
                                Spacer()
                                Text(checked & (1<<i) == 0 ? "0\(i+1)" : "✓").font(.code(12))
                            }
                            Text(part.rawValue).font(.headline)
                        }.padding(14).foregroundStyle(part == wes ? Palette.bg : Palette.ink)
                            .background(part == wes ? Palette.gold : Palette.raised,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                }
            }
            VStack(alignment:.leading,spacing:8) {
                Text(["Sing before you play","Double the melody","Start with three notes","Make room for the soloist","Find a round, clear attack"][index]).font(.display(25))
                Text([
                    "Listen to one bar without looking at the neck. Hum its last note. Echo the whole bar slowly, then connect ii, V and I. Try the line in a second key.",
                    "Let the side of your first finger touch the middle string to silence it. Brush across all three strings with your thumb. The two outside notes should sound like one wider voice.",
                    "Choose maj7 with the root on string 6. Hear the chord, then pick each note from low to high. Change to dominant 7 and listen for the lowered seventh. Repeat with a string 5 root.",
                    "Start with ii–V–I at 80 BPM. Play the shell on beat 1, then on the ‘and’ of 2. Use smaller movements between chords and keep the bass player audible.",
                    "Try the neck pickup with the guitar volume up. Soften the treble gradually. Compare the same phrase picked with your thumb and a pick before adding effects."
                ][index]).font(.system(size:14)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            }
            switch wes {
            case .bebop: BebopView(clock:clock,input:input,sequence:sequence,library:library)
            case .octaves: OctaveLab(input:input,tones:tones,sequence:sequence)
            case .shapes:
                JazzShapesView(tones:tones,input:input,sequence:sequence)
                DisclosureGroup("Identify a full strum",isExpanded:$identify){ if identify { ChordRecognitionView(input:input,setup:$setup) } }
            case .changes: ProgressionView(clock:clock,tones:tones)
            case .tone: ToneHostView(setup:$setup)
            }
            HStack {
                Button(checked & (1<<index) == 0 ? "Mark practiced" : "✓ Practiced") {checked ^= 1<<index}.buttonStyle(ActionStyle())
                Spacer()
                if index<4 { Button("Next  ·  "+WesSection.allCases[index+1].rawValue) {wes = WesSection.allCases[index+1]}.buttonStyle(ActionStyle(prominent:true)) }
            }
        }.onChange(of:wes){ _ in tones.stop();clock.stop();sequence.stop();identify=false }
    }
}

struct OctaveLab:View {
    @ObservedObject var input:GuitarInput
    @ObservedObject var tones:TonePlayer
    @ObservedObject var sequence:NoteSequence
    @State private var low=0
    @State private var fret=5
    var body:some View {
        let pitch = GuitarTuning.all[0].notes[low]+fret
        let top = fret+(low < 2 ? 2 : 3)
        Panel {
            VStack(alignment:.leading,spacing:16) {
                Picker("String pair",selection:$low) {
                    ForEach(0..<4){i in Text("\(6-i) → \(4-i)").tag(i)}
                }.pickerStyle(.segmented)
                Stepper("Starting fret  \(fret)",value:$fret,in:1...12)
                HStack {
                    Text("\(Music.name(pitch))    •    fret \(fret)").font(.display(21))
                    Spacer();Text("×   mute \(5-low)").foregroundStyle(Palette.muted);Spacer()
                    Text("\(Music.name(pitch+12))    •    fret \(top)").font(.display(21))
                }.foregroundStyle(Palette.gold)
                HStack {
                    Button("Hear together"){tones.play([pitch,pitch+12])}.buttonStyle(ActionStyle(prominent:true))
                    Button("Hear separately"){tones.play([pitch,pitch+12],arpeggiate:true)}.buttonStyle(ActionStyle())
                }
                Text("For the pitch check, play the two notes separately. Then move both fingers up two frets and play them together.").foregroundStyle(Palette.muted)
                SequenceControls(sequence:sequence,input:input,notes:[pitch,pitch+12])
            }
        }.onChange(of:low){_ in sequence.stop()}.onChange(of:fret){_ in sequence.stop()}
    }
}
