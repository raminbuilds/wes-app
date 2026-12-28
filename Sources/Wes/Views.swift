import SwiftUI
import CoreAudio
#if canImport(MusicCore)
import MusicCore
#endif

// Keep the high-frequency meter and sequencer publishers out of unrelated pages.
@MainActor final class PracticeRoom: ObservableObject {
    let input = GuitarInput()
    let tones = TonePlayer()
    let training = Training()
    let practice = ChordPractice()
    let fret = FretDrill()
    let sequence = NoteSequence()
    let clock = JazzClock()
    let metronome = PulseClock()
    let library = PhraseLibrary()
    let notebook = Notebook()
    let standards = StandardsPlayer()
    let book = SongBook()
    func reset() {
        tones.stop(); clock.stop(); sequence.stop(); fret.stop()
        input.enableChordRecognition(false)
    }
}

struct RootView: View {
    @StateObject private var room = PracticeRoom()
    @State private var page: WorkspaceTab = .standards
    @State private var lab: LabSection = .tuner
    @State private var wes: WesSection = .bebop
    @State private var setup = false
    @AppStorage("concertA") private var concertA = 440.0
    private var input: GuitarInput { room.input }
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Palette.line).frame(width:1)
            if page == .metro { MetronomePage(clock:room.metronome) }
            else if page == .notes { NotesPage(store:room.notebook,input:input,setup:$setup) }
            else if page == .standards {
                StandardsView(player:room.standards,book:room.book)
            } else {
                ScrollView {
                    WorkspaceView(tab: page, lab: $lab, wes: $wes, input: input, tones: room.tones,
                        training: room.training, practice: room.practice, fret: room.fret, sequence: room.sequence,
                        clock: room.clock, library: room.library, setup: $setup)
                        .frame(maxWidth: 940).padding(30).frame(maxWidth:.infinity)
                }.id(page.rawValue+lab.rawValue)
            }
        }
        .background(Palette.bg)
        .tint(Palette.gold)
        .preferredColorScheme(.dark)
        .foregroundStyle(Palette.ink)
        .sheet(isPresented:$setup) {
            ScrollView {
                AudioSetup(input:input,concertA:$concertA).padding(26)
            }.frame(width:530,height:550).background(Palette.bg).foregroundStyle(Palette.ink).tint(Palette.gold)
        }
        .onAppear { input.reference = concertA; room.book.load(into:room.standards) }
        .onChange(of:concertA) { input.reference = $0; room.standards.tune($0); room.clock.stop(); room.tones.stop() }
        .onReceive(input.$pitch) { pitch in
            let pitch = room.tones.demonstrating ? nil : pitch
            if page == .lab && lab == .ear {
                if room.training.mode == .fret { room.fret.observe(pitch,tolerance:input.tolerance) } else { room.training.observe(pitch,tolerance:input.tolerance) }
            }
            if page == .lab && lab == .chords { room.practice.observe(pitch) }
            if page == .lock || page == .wes { room.sequence.observe(pitch); room.fret.observe(pitch) }
        }
        .onChange(of:page) { _ in room.reset(); room.standards.shutdown() }
        .onChange(of:lab) { _ in room.reset() }
        .onReceive(room.tones.$demonstrating) { active in
            if active {
                room.training.observe(nil)
                room.fret.observe(nil)
                room.sequence.observe(nil)
            }
        }
        .onReceive(room.tones.$error) { if let error = $0 { input.message = error } }
        .onDisappear { room.reset(); room.standards.shutdown(); room.metronome.stop(); input.stop() }
    }
    private var sidebar: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:11) {
                Group {
                    if let logo = NSImage(named:"WesLogo") {
                        Image(nsImage:logo).resizable().scaledToFit()
                    } else { Text("W.").font(.italicDisplay(31)).foregroundStyle(Palette.gold) }
                }.frame(width:50,height:50)
                    .clipShape(RoundedRectangle(cornerRadius:12,style:.circular))
                    .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Palette.gold.opacity(0.28)))
                Text("Wes").font(.italicDisplay(35)).foregroundStyle(Palette.ink)
            }.padding(.leading,21).padding(.top,18).padding(.bottom,21)
            group("Practice")
            nav(.lab,"Tuner","tuningfork",.tuner,"1")
            nav(.lab,"Ear trainer","ear",.ear,"2")
            nav(.lab,"Chord studio","guitars",.chords,"3")
            nav(.lab,"Identify chord","waveform",.identify,"4")
            MetroLink(clock:room.metronome,selected:page == .metro) { page = .metro }
            group("Jazz room").padding(.top,15)
            nav(.standards,"Standards","music.note.list",nil,"5")
            nav(.wes,"Wes Montgomery","music.quarternote.3",nil,"6")
            nav(.lock,"Jazz lock-in","graduationcap",nil,"7")
            nav(.syllabus,"Syllabus","text.book.closed",nil,"8")
            nav(.notes,"Notes","square.and.pencil",nil,"9")
            Spacer(minLength:0)
            StringsDecoration().frame(maxHeight:136).accessibilityHidden(true)
            SidebarInput(input:input,setup:$setup).padding(14)
        }.frame(width:208).frame(maxHeight:.infinity).background(Palette.sidebar)
    }
    private func group(_ name:String) -> some View {
        Text(name.uppercased()).font(.system(size:10,weight:.semibold)).tracking(1.8)
            .foregroundStyle(Palette.muted).padding(.leading,24).padding(.bottom,10)
    }
    private func nav(_ tab: WorkspaceTab, _ name:String,_ symbol:String,_ section:LabSection?,_ key:KeyEquivalent) -> some View {
        let selected = tab == page && (section == nil || section == lab)
        return Button {
            page = tab
            if let section { lab = section }
        } label: {
            HStack(spacing:10) {
                Image(systemName:symbol).font(.system(size:15,weight:.medium)).frame(width:20)
                Text(name).font(.system(size:13.5,weight:selected ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.9)
                Spacer(minLength:1)
            }.foregroundStyle(selected ? Palette.gold : Palette.ink.opacity(0.85))
            .padding(.horizontal,11).frame(maxWidth:.infinity,minHeight:33)
            .background(selected ? Palette.gold.opacity(0.115) : Color.clear,in:RoundedRectangle(cornerRadius:8))
            .overlay(alignment:.leading) { if selected { Capsule().fill(Palette.gold).frame(width:3,height:19) } }
            .contentShape(Rectangle())
        }.buttonStyle(NavButtonStyle()).keyboardShortcut(key,modifiers:.command)
            .padding(.horizontal,12).padding(.vertical,1)
    }
}
struct NavButtonStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Palette.ink.opacity(hover ? 0.055 : 0),in:RoundedRectangle(cornerRadius:8))
            .onHover { hover = $0 }.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct StringsDecoration: View {
    var body: some View {
        Canvas { context,size in
            let w = size.width, h = size.height
            for i in 0..<17 {
                let k = Double(i)/16
                var path = Path()
                path.move(to:CGPoint(x:-4,y:h*(0.19+k*0.63)))
                path.addCurve(to:CGPoint(x:w+4,y:h*(0.33+0.29*k)),control1:CGPoint(x:w*0.39,y:h*(1.65-k*1.4)),control2:CGPoint(x:w*0.74,y:h*(-0.72+1.48*k)))
                context.stroke(path,with:.color(Palette.gold.opacity(0.17+0.28*k)),lineWidth:0.65)
            }
        }.clipped()
    }
}
struct SidebarInput: View {
    @ObservedObject var input: GuitarInput
    @Binding var setup: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Circle().fill(input.running ? Palette.gold : Palette.muted).frame(width:6,height:6)
                Text(input.reconnecting ? "Reconnecting…" : input.running ? "Input \(input.channel+1)" : "Input off").font(.system(size:12,weight:.medium)).foregroundStyle(Palette.ink)
                Spacer()
                Button { setup = true } label: { Image(systemName:"slider.horizontal.3").frame(width:22,height:20) }
                    .buttonStyle(.plain).help("Audio setup").accessibilityLabel("Audio setup").keyboardShortcut(",",modifiers:.command)
            }
            Text(input.selectedDevice?.name ?? "No device").font(.system(size:12)).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
            Meter(level:input.level)
            Button { if input.running { input.stop() } else if !input.message.isEmpty || input.selectedDevice == nil { setup = true } else { input.start() } } label: {
                Text(input.running ? "Stop input" : input.message.isEmpty && input.selectedDevice != nil ? "Start input" : "Audio setup")
                    .font(.system(size:12,weight:.medium)).frame(maxWidth:.infinity).padding(.vertical,7)
                    .background(Palette.raised,in:RoundedRectangle(cornerRadius:6))
            }.buttonStyle(.plain)
        }.padding(13).framed(11)
    }
}
struct AudioSetup: View {
    @ObservedObject var input: GuitarInput
    @Binding var concertA: Double
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SectionHeading(index: "Configuration", title: "Audio setup", subtitle: "Choose your guitar interface and input.")
                Button("Done") { dismiss() }.buttonStyle(ActionStyle())
            }
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Input device")
                Picker("Input device", selection: Binding(get: { input.deviceID }, set: { input.changeDevice($0) })) {
                    if input.deviceID == 0 { Text(input.devices.isEmpty ? "No devices found" : "Choose a device").tag(AudioDeviceID(0)) }
                    ForEach(input.devices) { device in Text(device.name).tag(device.id) }
                }.labelsHidden().pickerStyle(.menu)
                if let device = input.selectedDevice {
                    Eyebrow(text: "Physical input channel")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))], spacing: 6) {
                        ForEach(0..<device.channels, id: \.self) { i in
                            VStack(spacing: 4) {
                                Button("Input \(i+1)") { input.changeChannel(i) }
                                    .buttonStyle(ActionStyle(prominent: input.channel == i))
                                Meter(level: input.channelLevels.indices.contains(i) ? input.channelLevels[i] : -80)
                                Text(input.channelLevels.indices.contains(i) ? String(format: "%.0f dB", input.channelLevels[i]) : "—")
                                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                }
                Button("Refresh devices") { input.refreshDevices() }.buttonStyle(ActionStyle())
            }
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Reference pitch")
                HStack {
                    Text("A4 = \(Int(concertA)) Hz").monospacedDigit()
                    Slider(value: $concertA, in: 430...450, step: 1)
                    Button("440") { concertA = 440 }.buttonStyle(ActionStyle())
                }
            }
            Meter(level: input.level)
            Text(input.running ? String(format: "Input %d · %.1f dBFS · %.0f Hz", input.channel+1, input.level, input.sampleRate) : "Input stopped")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Palette.muted)
            Text("Start input and watch the channel meters while playing. Select the channel that responds.")
                .font(.system(size: 12)).foregroundStyle(Palette.muted)
            Text("Connect your guitar to the interface’s instrument input. Select its channel and set the gain so the signal stays below clipping. On macOS, set Mic Mode to Standard if channels seem duplicated.")

                .font(.system(size: 13)).foregroundStyle(Palette.muted)
            if !input.message.isEmpty { Text(input.message).font(.system(size: 12)).foregroundStyle(Palette.amber) }
            Button(input.reconnecting ? "Cancel reconnect" : input.running ? "Stop input" : "Start input") {
                if input.running || input.reconnecting { input.stop() } else { input.start() }
            }.buttonStyle(ActionStyle(prominent: true))
        }
    }
}


struct TunerView: View {
    @ObservedObject var input: GuitarInput
    @ObservedObject var tones: TonePlayer
    @Binding var setup: Bool
    @State private var tuning = GuitarTuning.all[0]
    @State private var string: Int?
    private var target: Int? { string.map { tuning.notes[$0] } }
    private var cents: Double {
        guard let p = input.pitch else { return 0 }
        guard let target else { return p.cents }
        return 1200*log2(p.frequency/Music.frequency(target,reference:input.reference))
    }
    var body: some View {
        VStack(alignment:.leading,spacing:19) {
            HStack {
                VStack(alignment:.leading,spacing:8) { Overline("Pitch & tuning"); Text("Guitar tuner").font(.display(38)) }
                Spacer()
                Button("A4  ·  \(Int(input.reference)) Hz") { setup = true }.buttonStyle(ActionStyle())
            }
            Panel {
                VStack(spacing:15) {
                    HStack {
                        Eyebrow(text:target.map { "Target  ·  "+Music.name($0) } ?? "Chromatic")
                        Spacer()
                        Button("Auto detect") { string = nil }.buttonStyle(ActionStyle(prominent:string == nil))
                    }
                    ZStack(alignment:.bottom) {
                        TuningArc(cents:cents,active:input.pitch != nil)
                        VStack(spacing:4) {
                            Text(input.pitch.map { Music.name($0.midi) } ?? "—").font(.display(71))
                                .foregroundStyle(input.pitch != nil && abs(cents) < 5 ? Palette.gold : Palette.ink)
                            Text(input.pitch.map { String(format:"%.1f Hz", $0.frequency) } ?? (input.running ? "Play a single note" : "Input off"))
                                .font(.code(13)).foregroundStyle(Palette.muted)
                        }.padding(.bottom,7)
                    }.frame(maxWidth:540).frame(height:178)
                    HStack {
                        Text("FLAT"); Spacer()
                        Text(input.pitch == nil ? "— cents" : String(format:"%+.1f cents",cents)).foregroundStyle(Palette.gold)
                        Spacer(); Text("SHARP")
                    }.frame(maxWidth:495).font(.code(12)).foregroundStyle(Palette.muted)
                    if !input.message.isEmpty { Text(input.message).font(.caption).foregroundStyle(Palette.amber) }
                    HStack {
                        Button(input.reconnecting ? "Cancel reconnect" : input.running ? "Stop input" : "Start guitar input") {
                            if input.running || input.reconnecting { input.stop() } else { input.start() }
                        }.buttonStyle(ActionStyle(prominent:!input.running))
                        Button("Audio setup") { setup = true }.buttonStyle(ActionStyle())
                    }
                }.frame(maxWidth:.infinity)
            }
            Panel {
                VStack(alignment:.leading,spacing:14) {
                    HStack {
                        Eyebrow(text:"String targets")
                        Spacer()
                        Picker("Tuning",selection:$tuning) {
                            ForEach(GuitarTuning.all) { Text($0.name).tag($0) }
                        }.labelsHidden().frame(width:154).onChange(of:tuning) { _ in string = nil }
                    }
                    HStack(spacing:8) {
                        ForEach(0..<6) { i in
                            Button { string = i } label: {
                                VStack(spacing:6) {
                                    Text("0\(6-i)").font(.code(10))
                                    Text(Music.name(tuning.notes[i])).font(.display(23))
                                }.frame(maxWidth:.infinity).padding(.vertical,10)
                                .foregroundStyle(string == i ? Palette.bg : Palette.ink)
                                .background(string == i ? Palette.gold : Palette.raised,in:RoundedRectangle(cornerRadius:8))
                            }.buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Text("Choose a string or tune freely in Auto detect.").font(.system(size:12)).foregroundStyle(Palette.muted)
                        Spacer()
                        Button { tones.play(target.map { [$0] } ?? tuning.notes,arpeggiate:target == nil,reference:input.reference) } label: {
                            Label("Play reference", systemImage:"speaker.wave.2")
                        }.buttonStyle(ActionStyle())
                    }
                }
            }
        }
    }
}
struct TuningArc: View {
    let cents: Double
    let active: Bool
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            func point(_ t: Double, _ lift: Double) -> CGPoint {
                CGPoint(x:w/2+(w/2-14-lift)*sin(t*1.34),y:h+10-(h-5-lift)*cos(t*1.34))
            }
            for i in -50...50 {
                let x = Double(i)/50
                var tick = Path()
                tick.move(to:point(x,0)); tick.addLine(to:point(x,i%10 == 0 ? 22 : i%5 == 0 ? 14 : 7))
                ctx.stroke(tick,with:.color(abs(i)<=5 ? Palette.gold : Palette.muted.opacity(i%5 == 0 ? 0.92 : 0.48)),lineWidth:i%10 == 0 ? 1.7 : 0.85)
            }
            if active {
                let x = min(1,max(-1,cents/50))
                var marker = Path()
                marker.move(to:point(x,-9)); marker.addLine(to:point(x,35))
                ctx.stroke(marker,with:.color(abs(cents)<5 ? Palette.ink : Palette.gold),style:StrokeStyle(lineWidth:3.6,lineCap:.round))
            }
        }.accessibilityHidden(true)
    }
}
