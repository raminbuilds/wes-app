import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct LockInView:View {
    @ObservedObject var input:GuitarInput
    @Binding var setup:Bool
    @AppStorage("course5.position") var position=0
    @StateObject private var coach = Coach()
    var item:Lesson { Lesson.all[min(14,max(0,position))] }
    func go(_ id:Int) {
        coach.stop(); coach.status=""; coach.result=Review(); coach.heard=0
        if id == 5 && coach.quality == .dim7 { coach.quality = .minor7 }
        coach.line=id == 12 ? Int.random(in:0..<99999) : 0
        coach.attempts=0; coach.rests=[]; position=id
    }
    var body:some View {
        VStack(alignment:.leading,spacing:17) {
            HStack {
                VStack(alignment:.leading,spacing:6) { Overline("Guitar course   /   Stage \(item.stage+1) of 6"); Text("Jazz lock-in").font(.display(35)) }
                Spacer()
                Button("Previous") {go(item.id-1)}.buttonStyle(ActionStyle()).disabled(item.id == 0)
                Button("Next lesson") {go(item.id+1)}.buttonStyle(ActionStyle(prominent:true)).disabled(item.id==14)
            }
            HStack(spacing:6) {
                ForEach(0..<6,id:\.self) { i in
                    Button {go(Lesson.all.first{$0.stage == i}!.id)} label:{
                        VStack(alignment:.leading,spacing:6) {
                            Text("0\(i+1)").font(.code(11))
                            Text(Lesson.stages[i]).font(.system(size:13,weight:.semibold)).lineLimit(2).minimumScaleFactor(0.8).frame(height:33,alignment:.topLeading)
                        }.padding(11).frame(maxWidth:.infinity,alignment:.leading)
                            .foregroundStyle(item.stage == i ? Palette.bg : Palette.ink)
                            .background(item.stage == i ? Palette.gold : Palette.raised,in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                ForEach(Lesson.all.filter{$0.stage == item.stage}) { l in
                    Button {go(l.id)} label:{
                        Text(l.code+"   "+l.title).font(.system(size:12,weight:.medium)).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading)
                            .foregroundStyle(l.id == item.id ? Palette.gold : Palette.muted).padding(.vertical,6)
                            .overlay(alignment:.bottom){ Rectangle().fill(l.id == item.id ? Palette.gold : Palette.line).frame(height:1) }
                    }.buttonStyle(.plain)
                }
            }
            Text(item.title).font(.display(28))
            Text(item.why).font(.system(size:15)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            Panel {
                VStack(alignment:.leading,spacing:12) {
                    Overline("Try it")
                    Text(item.tryIt).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                    if item.id < 14 { DrillDesk(id:item.id,input:input,coach:coach,setup:$setup) }
                    else { ReportPage(coach:coach) }
                }
            }
            Text(item.goal).font(.callout).foregroundStyle(Palette.muted).fixedSize(horizontal:false,vertical:true)
        }.onChange(of:input.reference) { _ in coach.stop() }.onDisappear { coach.close() }
    }
}

struct DrillDesk:View {
    let id:Int
    @ObservedObject var input:GuitarInput
    @ObservedObject var coach:Coach
    @Binding var setup:Bool
    @StateObject private var examples = JazzClock()
    @State private var technique = Articulation.legato
    var plan:Rehearsal { coach.make(id) }
    var active:Bool { coach.running || coach.loading }
    var bar:Int { min(plan.chart.bars-1,max(0,coach.beat/4)) }
    var prompt:String {
        if !coach.running { return id == 0 ? "Ready for ten notes?" : "\(plan.chart.bars) bars   ·   \(plan.bpm) BPM" }
        if id == 0 {return "Play \(Music.name(coach.root)) on string \(6-coach.string)"}
        if coach.beat < 0 {return "Count in   ·   \(5+coach.beat)"}
        let mark = (7...9).contains(id) ? ["A","B","A","C"][bar/8]+"   " : ""
        let cue = id == 4 && bar>1 || coach.rests.contains(bar) ? "Rest" : id == 12 ? (bar<2 ? "Listen" : "Answer") : plan.chart.chord(bar*4).label(coach.key)
        return "\(mark)Bar \(bar+1)   ·   Beat \(coach.beat%4+1)     \(cue)"
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            if id != 0 { controls.disabled(active) }
            if id == 4 {
                HStack {
                    Picker("Articulation",selection:$technique) {
                        ForEach(Articulation.allCases) { mode in Text(mode.rawValue).tag(mode) }
                    }
                    Button("Hear example") { examples.bpm = 90; examples.playArticulation(technique) }
                }.disabled(active)
            }
            HStack {
                Text(prompt).font(.display(22)).foregroundStyle(Palette.gold)
                Spacer()
                if id==12 { Text("Attempt \(min(3,coach.attempts+(active ? 0 : 1))) / 3") }
                else if !coach.audition { Text("\(coach.heard) \(id == 0 ? "in a row" : "notes")").font(.code(12)) }
            }
            HStack {
                if active {
                    Button(coach.loading ? "Cancel" : "Stop") {coach.stop()}.buttonStyle(ActionStyle(prominent:true))
                } else {
                    Button(input.running ? "Check take" : "Start input") {
                        if input.running {coach.start(id,input,model:false)} else {input.start()}
                    }.buttonStyle(ActionStyle(prominent:true))
                    if id != 0 { Button(plan.targets.isEmpty ? "Play backing" : "Listen first") {coach.start(id,input,model:true)}.buttonStyle(ActionStyle()) }
                    if id == 12 { Button("New call"){ coach.line=Int.random(in:0..<99999);coach.attempts=0 }.buttonStyle(ActionStyle()) }
                }
                Spacer()
                Button("Audio setup"){setup=true}.buttonStyle(.plain).foregroundStyle(Palette.gold)
            }
            if !input.message.isEmpty { Text(input.message).foregroundStyle(Palette.amber) }
            if !coach.status.isEmpty { Text(coach.status+"   "+coach.result.summary).foregroundStyle(Palette.gold).fixedSize(horizontal:false,vertical:true) }
            if id != 0 {
                Marks(report:coach.result,keys:coach.mask(id))
                if id == 6 || id == 11 {
                    Text("\(coach.mask(id).nonzeroBitCount) of \(id == 6 ? 3 : 4) keys passed").font(.callout)
                    Button("Move up a fourth") { coach.key=(coach.key+5)%12 }.disabled(active)
                }
            }
            hints
            DisclosureGroup("Listening settings") {
                VStack(alignment:.leading) {
                    Text("Use headphones. Set the gate just above your quiet input. Positive latency correction moves detected notes earlier.").foregroundStyle(Palette.muted)
                    ListeningCheck(input:input,coach:coach)
                    Slider(value:$coach.gate,in:-75 ... -24,step:1){ Text("Noise gate  \(Int(coach.gate)) dB") }
                    Slider(value:$coach.compensation,in:-80 ... 200,step:5){Text("Latency  \(Int(coach.compensation)) ms")}
                }.padding(.top,9)
            }.disabled(active)
        }.onChange(of:active){ if $0 { examples.stop() } }.onDisappear{examples.stop()}
    }
    @ViewBuilder var controls:some View {
        HStack {
            KeyPicker(key:$coach.key)
            if id == 1 || id == 5 {
                Picker("Chord",selection:$coach.quality) {
                    ForEach(JazzQuality.allCases.prefix(id == 1 ? 5 : 4),id:\.self){q in Text(q.rawValue).tag(q)}
                }
            }
            if id == 1 || id == 2 {
                Picker("Start",selection:$coach.bass){Text("6 · E").tag(0); Text("5 · A").tag(1)}.frame(width:140)
            }
            if id == 3 {Stepper("\(coach.tempo) BPM",value:$coach.tempo,in:100...120,step:5).fixedSize()}
            if id == 11 {Picker("Line",selection:$coach.line){ ForEach(0..<3){i in Text("Enclosure \(i+1)").tag(i)} }}
            if id == 9 {
                Menu("Rest bars  ·  \(coach.rests.count)"){
                    ForEach(0..<32){ i in Button((coach.rests.contains(i) ? "✓ " : "")+"Bar \(i+1)") {
                        if !coach.rests.insert(i).inserted {coach.rests.remove(i)}
                    }}
                }.fixedSize()
            }
        }
    }
    @ViewBuilder var hints:some View {
        if id == 0 {
            DisclosureGroup("Study the two low strings") {
                VStack(alignment:.leading,spacing:9) {
                    Text("Frets 0–11 from left to right. The 12th fret repeats the open note.")
                        .foregroundStyle(Palette.muted).padding(.top,8)
                    ForEach([40,45],id:\.self) { open in
                        HStack(spacing:3) {
                            ForEach(0..<12) { i in
                                VStack(spacing:4) {
                                    Text("\(i)").font(.code(10)).foregroundStyle(Palette.muted)
                                    Text(Music.name(open+i,octave:false)).font(.code(13))
                                        .foregroundStyle([0,2,4,5,7,9,11].contains((open+i)%12) ? Palette.gold : Palette.ink)
                                }.frame(maxWidth:.infinity).padding(.vertical,8).background(Palette.bg,in:RoundedRectangle(cornerRadius:5))
                            }
                        }
                    }
                }
            }
        }
        if id == 2 || id == 5 || id == 11 {
            DisclosureGroup("Find these notes on the guitar") {
                Fretboard(highlighted:Set(plan.targets.map(\.note)),lastFret:16,markedRoot:coach.key)
            }
        }
        if id == 1,let shape = JazzVoicings.shapes(root:coach.key,quality:coach.quality,bassString:coach.bass,shell:true).first {
            Text("Low E to high E    "+shape.frets.map{$0<0 ? "×" : String($0)}.joined(separator:"    ")).font(.code(14))
            JazzShapeDiagram(shape:shape).frame(maxWidth:250)
        } else if id != 12 && !plan.targets.isEmpty {
            let b = id == 7 ? bar : 0
            let notes = plan.targets.filter{ id != 7 || Int($0.beat/4)==b }
            Text(notes.prefix(16).map{Music.name($0.note)}.joined(separator:"   ")).font(.code(13)).foregroundStyle(Palette.muted)
        } else if id == 8 || id == 9 || id == 10 || id == 13 {
            let e = plan.chart.chord(bar*4)
            Text(e.label(coach.key)+"     "+e.formula.tones.map{e.spelled($0,coach.key)}.joined(separator:"   ")+"     →     "+plan.chart.chord((bar+1)%plan.chart.bars*4).label(coach.key)).font(.code(14))
        }
    }
}
struct Marks:View {
    let report:Review
    let keys:Int
    var body:some View {
        HStack {
            metric("Harmony",report.harmony); metric("Swing",report.swing); metric("Space",report.space);metric("Keys","\(keys.nonzeroBitCount) / 12")
        }.padding(12).background(Palette.bg,in:RoundedRectangle(cornerRadius:8))
    }
    func metric(_ name:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:5){Text(name).font(.caption).foregroundStyle(Palette.muted);Text(value).font(.code(12))}
            .frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct ReportPage:View {
    @ObservedObject var coach:Coach
    var body:some View {
        ForEach(Lesson.all.dropLast()) { l in
            let bits = coach.mask(l.id)
            let report = (UserDefaults.standard.data(forKey:"report5.\(l.id)").flatMap{try? JSONDecoder().decode(Review.self,from:$0)}) ?? Review()
            Text(l.code+"   "+l.title).font(.headline)
            if !report.summary.isEmpty { Text(report.summary).foregroundStyle(Palette.muted) }
            Marks(report:report,keys:bits)
            let recent = coach.history(l.id)
            if let last = recent.first {
                Text(last.context+" · "+last.time.formatted(date:.abbreviated,time:.shortened)).font(.callout).foregroundStyle(Palette.muted)
                if let prior = recent.dropFirst().first(where:{ $0.context == last.context }) {
                    DisclosureGroup("Compare with "+prior.time.formatted(date:.abbreviated,time:.shortened)) {
                        VStack(alignment:.leading) {
                            Text(prior.report.summary)
                            Text("Harmony \(prior.report.harmony)   ·   Swing \(prior.report.swing)   ·   Space \(prior.report.space)")
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
                    }
                }
            }
            if l.id == 11 { Picker("Line",selection:$coach.line) { ForEach(0..<3) { i in Text("Enclosure \(i+1)").tag(i) } } }
            if l.id != 0 {
                HStack { ForEach(0..<12){ i in Text(Music.name(i+60,octave:false)).font(.code(12)).foregroundStyle(bits & (1<<i) != 0 ? Palette.gold : Palette.muted).frame(maxWidth:.infinity) } }
            }
            Rule()
        }
    }
}

private struct ListeningCheck:View {
    @ObservedObject var input:GuitarInput
    @ObservedObject var coach:Coach
    @StateObject private var clock = JazzClock()
    @State private var began:Double?
    @State private var quiet = false
    @State private var samples = [Double]()
    @State private var suggestion:Double?
    @State private var prompt = ""
    @State private var previous = -80.0
    @State private var lastBeat = -1
    private func cancel() { clock.stop(); began=nil; prompt=""; suggestion=nil }
    private func begin(_ silence:Bool) {
        cancel()
        quiet=silence; samples=[]; previous = -80; lastBeat = -1
        if !silence {
            clock.bpm=80; clock.style = .quarter; clock.startBand()
            guard clock.playing else {prompt=clock.error ?? "Couldn’t start click.";return}
        }
        began = ProcessInfo.processInfo.systemUptime
        prompt = silence ? "Mute the strings for two seconds." : "Play short muted notes with each click. First four clicks are a count-in."
    }
    private func measure(_ time:Double,_ envelope:[Double]) {
        guard let began else {return}
        for (index,level) in envelope.enumerated() {
            let elapsed = time-began-Double(envelope.count-index-1)*0.005
            if quiet { samples.append(level) }
            else {
                let beat = Int((elapsed/0.75).rounded())
                if beat >= 4 && beat <= 11 && lastBeat != beat && level > coach.gate && (previous < coach.gate || level-previous > 8) {
                    let offset = (elapsed-Double(beat)*0.75)*1000
                    if (-80...200).contains(offset) { samples.append(offset); lastBeat=beat }
                }
                previous = level
            }
        }
        guard time-began > (quiet ? 2 : 9) else {return}
        clock.stop(); self.began=nil
        suggestion = quiet ? ListeningEstimate.gate(samples) : ListeningEstimate.timing(samples)
        prompt = suggestion == nil ? (quiet ? "Too loud. Mute the strings and try again." : "Play more evenly and try again.") :
            (quiet ? "Suggested noise gate" : "Estimated offset includes your playing and audio latency.")
    }
    var body:some View {
        VStack(alignment:.leading) {
            HStack {
                if !input.running { Button("Start guitar input") { input.start() } }
                else if began != nil { Button("Cancel check") { cancel() } }
                else {
                    Button("Measure room noise") { begin(true) }
                    Button("Play along to estimate timing") { begin(false) }
                }
                if let value = suggestion {
                    Button("Apply \(Int(value)) \(quiet ? "dB" : "ms")") {
                        if quiet { coach.gate=value } else { coach.compensation=value }
                        cancel()
                    }
                }
            }
            if !prompt.isEmpty { Text(prompt).foregroundStyle(Palette.gold) }
        }.onReceive(input.calibrationFrames) { frame in measure(frame.0,frame.1) }
        .onChange(of:input.running) { _ in cancel() }
        .onChange(of:input.deviceID) { _ in cancel() }
        .onChange(of:input.channel) { _ in cancel() }
        .onChange(of:coach.loading || coach.running) { _ in cancel() }
        .onDisappear { cancel() }
    }
}
