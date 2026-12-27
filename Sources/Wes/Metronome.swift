import SwiftUI
import AVFoundation
#if canImport(WesSampler)
import WesSampler
#endif

private final class PulseSource:@unchecked Sendable {
    let raw:OpaquePointer
    init?(){guard let m=wm_create() else{return nil}; raw=m}
    deinit{wm_free(raw)}
}

struct PulseSettings:Codable {
    var bpm=100, beats=4, unit=4, division=1, voice=0
    var gain=0.65
    var pattern=[3,2,2,2]
    var valid:Bool {
        (20...300).contains(bpm) && (1...16).contains(beats) && [2,4,8,16].contains(unit)
        && (1...3).contains(division) && beats%division==0 && (0..<5).contains(voice)
        && (0...1).contains(gain) && pattern.count==beats && pattern.allSatisfy{(0...3).contains($0)}
    }
    var mask:UInt32 {
        pattern.enumerated().reduce(UInt32(0)){ $0 | UInt32($1.element)<<($1.offset*2) }
    }
    mutating func group(_ count:Int) {
        division=count
        pattern=(0..<beats).map{ $0==0 ? 3 : (count==1 || $0%count==0 ? 2 : 1) }
    }
    mutating func meter(_ n:Int,_ d:Int) {
        beats=n;unit=d
        group(d==8 && n>=6 && n%3==0 ? 3 : 1)
    }
}

@MainActor final class PulseClock:ObservableObject {
    static let sounds=["Woodblock","Beep","Rim click","Cowbell","Hi-hat"]
    @Published var settings=PulseSettings() {
        didSet {
            configure()
            if let data=try? JSONEncoder().encode(settings){ UserDefaults.standard.set(data,forKey:"wesMetronome") }
        }
    }
    @Published private(set) var running=false
    @Published private(set) var current = -1
    @Published var error=""
    private var engine:AVAudioEngine?
    private var source:PulseSource?
    private var timer:Timer?
    private var taps=[Double]()
    init(){
        if let data=UserDefaults.standard.data(forKey:"wesMetronome"),let s=try? JSONDecoder().decode(PulseSettings.self,from:data),s.valid { settings=s }
    }
    private func configure(){
        guard let source else {return}
        let s=settings
        wm_set(source.raw,Int32(s.bpm),Int32(s.beats),Int32(s.division),Int32(s.voice),s.mask)
        engine?.mainMixerNode.outputVolume=Float(s.gain)
    }
    func toggle(){
        if running {stop();return}
        error=""
        guard let src=PulseSource() else {error="Couldn’t prepare the metronome.";return}
        let audio=AVAudioEngine()
        let format=AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
        let node=AVAudioSourceNode(format:format){_,_,frames,list in
            guard let output=list.pointee.mBuffers.mData else {return kAudio_ParamError}
            wm_render(src.raw,output.assumingMemoryBound(to:Float.self),Int32(frames))
            return noErr
        }
        audio.attach(node);audio.connect(node,to:audio.mainMixerNode,format:format)
        source=src;engine=audio;configure()
        do { try audio.start() } catch { self.error=error.localizedDescription;stop();return }
        running=true
        let tick=Timer(timeInterval:1/60,repeats:true){[weak self] _ in
            Task { @MainActor in
                guard let self,let source=self.source else{return}
                let index=Int(wm_beat(source.raw))
                if index != self.current { self.current=index }
                if self.engine?.isRunning != true { self.stop() }
            }
        }
        RunLoop.main.add(tick,forMode:.common);timer=tick
    }
    func stop(){
        timer?.invalidate();timer=nil
        engine?.stop();engine=nil;source=nil;running=false;current = -1
    }
    func tempo(_ n:Int){
        let value=min(300,max(20,n))
        if settings.bpm != value { settings.bpm=value }
    }
    func tap(){
        let t=ProcessInfo.processInfo.systemUptime
        if let last=taps.last,t-last>3.1 {taps=[]}
        taps=Array((taps+[t]).suffix(6))
        if taps.count>1 {tempo(Int((Double(taps.count-1)*60/max(0.05,t-taps[0])).rounded()))}
    }
}

struct MetroLink:View {
    @ObservedObject var clock:PulseClock
    let selected:Bool
    let open:()->Void
    var body:some View {
        HStack(spacing:1){
            Button(action:open){
                HStack(spacing:10) {
                    Image(systemName:"metronome").font(.system(size:15)).frame(width:20)
                    Text(clock.running ? "\(clock.settings.bpm) BPM" : "Metronome").font(.system(size:13.5,weight:selected ? .semibold : .medium))
                    Spacer(minLength:0)
                }.padding(.leading,11).frame(height:33).contentShape(Rectangle())
            }.buttonStyle(.plain).keyboardShortcut("0",modifiers:.command).help("Metronome · ⌘0")
            SymbolButton(symbol:clock.running ? "stop.fill" : "play.fill",title:clock.running ? "Stop metronome" : "Start metronome",selected:clock.running){clock.toggle()}
        }.foregroundStyle(selected || clock.running ? Palette.gold : Palette.ink.opacity(0.85))
            .background(selected ? Palette.gold.opacity(0.115) : Color.clear,in:RoundedRectangle(cornerRadius:8))
            .overlay(alignment:.leading){if selected {Capsule().fill(Palette.gold).frame(width:3,height:19)}}
            .padding(.horizontal,12).padding(.vertical,1)
    }
}

private struct TempoWheel:View {
    @ObservedObject var clock:PulseClock
    @State private var angle:Double?
    @State private var tempo=0.0
    var body:some View {
        let bpm=clock.settings.bpm
        GeometryReader { geo in
            let diameter=min(geo.size.width,geo.size.height)
            ZStack {
                Circle().fill(RadialGradient(colors:[Palette.raised,Palette.sidebar],center:.center,startRadius:0,endRadius:diameter/2))
                Circle().stroke(Palette.line,lineWidth:1)
                Canvas {ctx,size in
                    ctx.translateBy(x:size.width/2,y:size.height/2)
                    let r=size.width/2-9
                    ctx.rotate(by:.degrees(Double(bpm)*3.6))
                    for i in 0..<100 {
                        let major=i%5==0
                        var line=Path()
                        line.move(to:CGPoint(x:0,y:-r))
                        line.addLine(to:CGPoint(x:0,y:-r+(major ? 19 : 9)))
                        ctx.stroke(line,with:.color(major ? Palette.gold : Palette.brass.opacity(0.68)),lineWidth:major ? 2.5 : 1)
                        ctx.rotate(by:.degrees(3.6))
                    }
                }
                Circle().stroke(Palette.line,lineWidth:1).padding(37)
                Circle().fill(Palette.gold).frame(width:9,height:9).offset(y:37-diameter/2).rotationEffect(.degrees(Double(bpm)*3.6))
                VStack(spacing:4) {
                    Text("\(bpm)").font(.system(size:diameter*0.23,weight:.medium,design:.rounded)).monospacedDigit()
                    Text("BPM").font(.code(13)).tracking(3).foregroundStyle(Palette.gold)
                }
                VStack {Image(systemName:"arrowtriangle.down.fill").font(.system(size:12)).foregroundStyle(Palette.gold).offset(y:-7);Spacer()}
            }.frame(width:diameter,height:diameter).contentShape(Circle())
            .gesture(DragGesture(minimumDistance:0).onChanged { e in
                let x=e.location.x-diameter/2,y=e.location.y-diameter/2
                guard hypot(x,y)>diameter*0.15 else { angle=nil;return }
                let a=atan2(y,x)
                if let last=angle {
                    let delta=atan2(sin(a-last),cos(a-last))
                    tempo=min(300,max(20,tempo+delta*50/Double.pi))
                    clock.tempo(Int(tempo.rounded()))
                } else {tempo=Double(bpm)}
                angle=a
            }.onEnded{_ in angle=nil})
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .accessibilityElement().accessibilityLabel("Tempo").accessibilityValue("\(bpm) BPM")
            .accessibilityAdjustableAction {clock.tempo(bpm+($0 == .increment ? 1 : -1))}
            .help("Turn clockwise to speed up. One turn changes the tempo by 100 BPM.")
        }
    }
}

struct MetronomePage:View {
    @ObservedObject var clock:PulseClock
    private var s:PulseSettings {clock.settings}
    private let names=["Silent","Soft","Regular","Strong"]
    private let symbols=["speaker.slash","minus","chevron.up","chevron.up.2"]
    var body:some View {
        GeometryReader {geo in
            let tight=geo.size.height<740
            VStack(alignment:.leading,spacing:tight ? 14 : 22) {
                HStack {
                    VStack(alignment:.leading,spacing:6) {
                        Overline("Practice   /   Time")
                        Text("Metronome").font(.display(36))
                    }
                    Spacer()
                    Button {clock.toggle()} label:{
                        Label(clock.running ? "Stop" : "Start",systemImage:clock.running ? "stop.fill" : "play.fill").frame(width:94,height:21)
                    }.buttonStyle(ActionStyle(prominent:true)).keyboardShortcut(.space,modifiers:[])
                }
                HStack(spacing:24) {
                    VStack(spacing:12) {
                        TempoWheel(clock:clock).frame(height:tight ? 245 : 300)
                        HStack(spacing:17) {
                            SymbolButton(symbol:"minus",title:"Decrease by 1 BPM"){clock.tempo(s.bpm-1)}
                            Button("Tap tempo"){clock.tap()}.buttonStyle(ActionStyle())
                            SymbolButton(symbol:"plus",title:"Increase by 1 BPM"){clock.tempo(s.bpm+1)}
                        }
                    }.frame(maxWidth:.infinity)
                    settings.frame(width:min(370,geo.size.width*0.44))
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                accents
                if !clock.error.isEmpty {Text(clock.error).foregroundStyle(Palette.amber)}
            }.padding(tight ? 20 : 30).frame(maxWidth:1000,maxHeight:.infinity).frame(maxWidth:.infinity)
        }
    }
    private var settings:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Text("Time signature").font(.headline)
                Spacer()
                Menu("Presets"){
                    ForEach([24,34,44,54,74,58,68,78,98,128],id:\.self) { code in
                        Button("\(code/10)/\(code%10)"){clock.settings.meter(code/10,code%10)}
                    }
                }.fixedSize()
            }
            HStack {
                Picker("Beats per bar",selection:Binding(get:{s.beats},set:{clock.settings.meter($0,s.unit)})) {
                    ForEach(1...16,id:\.self){Text("\($0)").tag($0)}
                }.labelsHidden()
                Text("/").font(.display(25)).foregroundStyle(Palette.gold)
                Picker("Note value",selection:Binding(get:{s.unit},set:{clock.settings.meter(s.beats,$0)})) {
                    ForEach([2,4,8,16],id:\.self){Text("\($0)").tag($0)}
                }.labelsHidden()
            }.controlSize(.large)
            HStack {
                Text("BPM counts")
                Spacer()
                Menu(pulse(s.division)){
                    ForEach([1,2,3].filter{s.beats%$0==0},id:\.self){ d in
                        Button(pulse(d)){clock.settings.group(d)}
                    }
                }.fixedSize()
            }
            Rule()
            Picker("Click sound",selection:$clock.settings.voice) {
                ForEach(PulseClock.sounds.indices,id:\.self){i in Text(PulseClock.sounds[i]).tag(i)}
            }
            HStack {
                Image(systemName:s.gain==0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                Slider(value:$clock.settings.gain,in:0...1).accessibilityLabel("Click volume")
                Text("\(Int((s.gain*100).rounded()))%").font(.code(12)).frame(width:42)
            }
        }.padding(21).framed()
    }
    private func pulse(_ d:Int)->String {
        let names=[1:"Whole",2:"Half",4:"Quarter",8:"Eighth",16:"Sixteenth"]
        let unit=d==1 ? s.unit : s.unit/2
        return (d==3 ? "Dotted " : "")+(names[unit] ?? "Beat")+(d>1 ? " · ×\(d)" : "")
    }
    private var accents:some View {
        VStack(alignment:.leading,spacing:13){
            HStack {
                Text("Beat accents").font(.headline)
                Spacer()
                Menu("Patterns"){
                    Button("Downbeat"){clock.settings.group(s.division)}
                    Button("All equal"){clock.settings.pattern=Array(repeating:2,count:s.beats)}
                    Button("Only 2 and 4"){clock.settings.pattern=[0,3,0,3]}.disabled(s.beats != 4)
                    Button("First beat only"){clock.settings.pattern=[3]+Array(repeating:0,count:s.beats-1)}
                    Button("Silent practice"){clock.settings.pattern=Array(repeating:0,count:s.beats)}
                }.fixedSize()
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:7),count:s.beats<=8 ? s.beats : (s.beats+1)/2),spacing:6) {
                ForEach(s.pattern.indices,id:\.self){i in pad(i)}
            }
            HStack(spacing:15) {
                Text("Click a beat to cycle").foregroundStyle(Palette.muted)
                ForEach([3,2,1,0],id:\.self){ i in Label(names[i],systemImage:symbols[i]).foregroundStyle(i==3 ? Palette.gold : Palette.ink)}
            }.font(.system(size:12))
        }.padding(18).framed()
    }
    private func pad(_ i:Int)->some View {
        let level=s.pattern[i], live=clock.current==i
        return Button {clock.settings.pattern[i]=(level+1)%4} label:{
            HStack(spacing:5) {
                Text("\(i+1)").font(.system(size:17,weight:.semibold,design:.rounded))
                Image(systemName:symbols[level]).font(.system(size:11,weight:.bold))
            }.frame(maxWidth:.infinity).frame(height:s.beats>8 ? 38 : 62)
                .foregroundStyle(live ? Palette.bg : [Palette.muted,Palette.muted,Palette.ink,Palette.gold][level])
                .background(live ? Palette.gold : level==3 ? Palette.gold.opacity(0.13) : level==0 ? Palette.bg : Palette.raised,in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(level==3 ? Palette.brass : Palette.line))
        }.buttonStyle(.plain).accessibilityLabel("Beat \(i+1)").accessibilityValue(names[level]).help(names[level]+" · Click to change accent")
    }
}
