import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct MixingDesk: View {
    @ObservedObject var player: StandardsPlayer
    @State private var showRoom = false
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 525
            let detail = geo.size.height > 580
            VStack(alignment:.leading,spacing:0) {
                HStack {
                    Text("Ensemble").font(.system(size:15,weight:.semibold))
                    Spacer()
                    Menu {
                        Button("Full band") { player.mix.voices(BandPart.allCases) }
                        Button("Piano trio") { player.mix.voices([.piano,.bass,.drums]) }
                        Button("Guitar trio") { player.mix.voices([.guitar,.bass,.drums]) }
                        Button("Bass & drums") { player.mix.voices([.bass,.drums]) }
                        Button("Practice comping") { player.mix.voices([.horn,.bass,.drums]) }
                        Button("Practice soloing") { player.mix.voices([.piano,.guitar,.bass,.drums]) }
                        Divider()
                        Button("Reset mix and sounds") {
                            for p in BandPart.allCases { player.patch(p,0) }
                            player.mix = Mix()
                            player.patch(.drums,player.groove.defaultKit,manual:false)
                        }
                    } label: { HStack(spacing:4) { Text("Presets"); Image(systemName:"chevron.down").font(.system(size:9)) }.foregroundStyle(Palette.gold) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }.padding(.horizontal,16).frame(height:compact ? 42 : 50)
                Rule()
                ForEach(BandPart.allCases) { part in
                    partView(part,detail:detail).frame(maxHeight:.infinity)
                    Rule()
                }
                HStack {
                    Image(systemName:player.silent ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width:18)
                    Text("Master").font(.system(size:12,weight:.medium))
                    LevelControl(value:$player.mix.master,title:"Master output")
                    SymbolButton(symbol:"slider.horizontal.3",title:"Room ambience",selected:showRoom) { showRoom.toggle() }
                        .popover(isPresented:$showRoom) {
                            VStack(alignment:.leading,spacing:13) {
                                Text("Room ambience").font(.headline)
                                Slider(value:$player.mix.room,in:0...1).tint(Palette.gold)
                                HStack { Text("Dry"); Spacer(); Text("Live room") }.font(.caption).foregroundStyle(Palette.muted)
                            }.padding(19).frame(width:252).background(Palette.panel)
                        }
                }.padding(.horizontal,14).frame(height:compact ? 45 : 56)
            }.frame(width:geo.size.width,height:geo.size.height).framed()
        }
    }
    private func partView(_ part:BandPart,detail:Bool) -> some View {
        let index = part.id
        let strip = player.mix.strips[index]
        let name = part.patches[strip.patch].name
        let active = player.mix.audible(part) && (part != .horn || !player.head.isEmpty)
        return VStack(alignment:.leading,spacing:detail ? 8 : 4) {
            HStack(spacing:5) {
                Button {
                    if active { player.mix.strips[index].muted = true; player.mix.strips[index].solo = false }
                    else {
                        player.mix.strips[index].muted = false
                        if player.mix.strips.contains(where:\.solo) { player.mix.strips[index].solo = true }
                    }
                } label: {
                    Image(systemName:active ? "checkmark.circle.fill" : "circle").font(.system(size:15))
                        .foregroundStyle(active ? Palette.gold : Palette.muted).frame(width:20,height:23)
                }.disabled(part == .horn && player.head.isEmpty).buttonStyle(.plain).help(active ? "Turn off \(name)" : "Turn on \(name)").accessibilityLabel("Enable \(name)").accessibilityValue(active ? "On" : "Off")
                Menu {
                    if part == .drums {
                        Button("Follow feel") { player.patch(.drums,player.groove.defaultKit,manual:false) }
                        Divider()
                    }
                    ForEach(part.patches.indices,id:\.self) { i in
                        Button { player.patch(part,i) } label: {
                            if i == strip.patch { Label(part.patches[i].name,systemImage:"checkmark") }
                            else { Text(part.patches[i].name) }
                        }
                    }
                } label: {
                    HStack(spacing:4) {
                        Text(part == .horn && player.head.isEmpty ? "Melody" : name).font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.88)
                        Image(systemName:"chevron.down").font(.system(size:8))
                    }.foregroundStyle(active ? Palette.ink : Palette.muted)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Spacer(minLength:0)
                flag("M","Mute "+name,strip.muted) {
                    player.mix.strips[index].muted.toggle()
                    if player.mix.strips[index].muted { player.mix.strips[index].solo = false }
                }
                flag("S","Solo "+name,strip.solo) {
                    player.mix.strips[index].solo.toggle()
                    if player.mix.strips[index].solo { player.mix.strips[index].muted = false }
                }.disabled(part == .horn && player.head.isEmpty && !strip.solo)
            }
            HStack(spacing:10) {
                LevelControl(value:$player.mix.strips[index].level,title:name+" volume",active:active)
                Text("\(Int((strip.level*100).rounded()))%").frame(width:32,alignment:.trailing)
                    .font(.code(11)).foregroundStyle(Palette.muted)
            }
            if detail {
                Text(["Comping","Shell voicings","Bass line",player.head.isEmpty ? "No melody attached" : "Melody","Time & fills"][index])
                    .font(.system(size:11)).foregroundStyle(Palette.muted)
            }
        }.padding(.horizontal,14)
    }
    private func flag(_ key:String,_ title:String,_ on:Bool, action:@escaping () -> Void) -> some View {
        Button(action:action) {
            Text(key).font(.system(size:11,weight:.semibold)).frame(width:23,height:22)
                .foregroundStyle(on ? Palette.bg : Palette.muted)
                .background(on ? Palette.gold : Palette.raised,in:RoundedRectangle(cornerRadius:5))
        }.buttonStyle(.plain).help(title).accessibilityLabel(title).accessibilityValue(on ? "On" : "Off")
    }
}

struct LevelControl: View {
    @Binding var value: Double
    let title: String
    var active = true
    var body: some View {
        GeometryReader { geo in
            let w = max(1,geo.size.width-11)
            ZStack(alignment:.leading) {
                Capsule().fill(Palette.line).frame(height:4)
                Capsule().fill(active ? Palette.gold : Palette.muted.opacity(0.55)).frame(width:w*value+5,height:4)
                Circle().fill(active ? Palette.ink : Palette.muted).frame(width:11,height:11).offset(x:w*value)
            }.frame(height:18).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged { event in
                    value = max(0,min(1,(event.location.x-5.5)/w))
                })
        }.frame(height:18).accessibilityElement().accessibilityLabel(title).accessibilityValue("\(Int(value*100)) percent")
            .accessibilityAdjustableAction { direction in value = min(1,max(0,value+(direction == .increment ? 0.05 : -0.05))) }
    }
}

struct Transport: View {
    @ObservedObject var player: StandardsPlayer
    let narrow: Bool
    @State private var tempo = false
    var body: some View {
        HStack(spacing:narrow ? 8 : 14) {
            Button { player.toggle() } label: {
                ZStack {
                    Circle().fill(Palette.gold)
                    if player.loading { ProgressView().controlSize(.small).tint(Palette.bg) }
                    else { Image(systemName:player.playing ? "pause.fill" : "play.fill").font(.system(size:18))
                        .foregroundStyle(Palette.bg).offset(x:player.playing ? 0 : 1.5) }
                }.frame(width:45,height:45)
            }.buttonStyle(.plain).keyboardShortcut(.space,modifiers:[])
                .accessibilityLabel(player.playing ? "Pause" : "Play").help("Play or pause · Space")
            SymbolButton(symbol:"stop.fill",title:"Stop and return to the first bar") { player.stop() }
            SymbolButton(symbol:"repeat",title:"Repeat section",selected:player.repeating) { player.repeating.toggle() }
            SymbolButton(symbol:"metronome",title:"Four-beat count-in from the start of a section",selected:player.countIn) { player.countIn.toggle() }
            Rectangle().fill(Palette.line).frame(width:1,height:34)
            HStack(spacing:4) {
                SymbolButton(symbol:"minus",title:"Slower") { player.bpm = max(40,player.bpm-1) }
                Button { tempo.toggle() } label: {
                    VStack(spacing:1) {
                        Text("\(player.bpm)").font(.system(size:19,weight:.semibold,design:.rounded)).monospacedDigit()
                        Text("BPM").font(.code(10)).foregroundStyle(Palette.gold)
                    }.frame(width:39)
                }.buttonStyle(.plain).help("Tempo and tap tempo").popover(isPresented:$tempo) {
                    VStack(spacing:14) {
                        Text("\(player.bpm) BPM").font(.display(26))
                        Slider(value:Binding(get:{Double(player.bpm)},set:{player.bpm = Int($0)}),in:40...260,step:1)
                        Button("Tap tempo") { player.tap() }.buttonStyle(ActionStyle(prominent:true))
                    }.padding(21).frame(width:260).background(Palette.panel).tint(Palette.gold)
                }
                SymbolButton(symbol:"plus",title:"Faster") { player.bpm = min(260,player.bpm+1) }
            }
            Spacer(minLength:0)
            option("Feel",player.groove.rawValue) {
                ForEach(Groove.allCases) { g in Button(g.rawValue) { player.groove = g } }
            }
            option("Transpose",player.shift == 0 ? "Original" : String(format:"%+d st",player.shift)) {
                ForEach(-6...6,id:\.self) { i in Button(i == 0 ? "Original" : String(format:"%+d semitones",i)) { player.shift = i } }
            }
            option("Section",player.length == 0 ? "Full chart" : (player.length == 1 ? "1 bar" : "\(player.length) bars")) {
                Button("Full chart") { player.region(0) }
                ForEach([1,2,4,8,16,32].filter { $0 < player.chart.bars },id:\.self) { n in
                    Button("\(n) \(n == 1 ? "bar" : "bars") from here") { player.region(n) }
                }
                Divider()
                Button("Start here") { player.setStart(player.bar) }
                Button("End here") { player.setEnd(player.bar) }
                Divider()
                Button("Reset tune settings") { player.resetTune() }
            }
        }.padding(.horizontal,narrow ? 15 : 25).frame(height:78).background(Palette.sidebar)
    }
    private func option<C: View>(_ title:String,_ value:String,@ViewBuilder choices:() -> C) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title.uppercased()).font(.system(size:9,weight:.semibold)).tracking(1).foregroundStyle(Palette.muted)
            Menu(value,content:choices)
                .menuStyle(.borderlessButton).fixedSize().font(.system(size:13,weight:.medium))
                .accessibilityLabel(title).accessibilityValue(value)
        }.frame(width:narrow ? 92 : 115,alignment:.leading)
    }
}
