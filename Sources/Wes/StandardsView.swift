import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct StandardsView: View {
    @ObservedObject var player: StandardsPlayer
    @ObservedObject var book: SongBook
    @State private var leadSheet = false
    @State private var browser = false
    @AppStorage("wesMixerVisible") private var mixer = true
    @State private var follow = true
    @State private var guide = false
    private var title: String { player.chart.title }
    var body: some View {
        GeometryReader { g in
            let narrow = g.size.width < 905
            let tight = g.size.height < 710
            VStack(spacing:0) {
                header(narrow:narrow,tight:tight)
                if !book.loading && book.charts.count <= StandardChart.studies.count {
                    Button("Open your FretFoundry library or import charts…") { browser = true }
                        .buttonStyle(.plain).foregroundStyle(Palette.gold).padding(.bottom,10)
                }
                if player.silent && player.error == nil {
                    Text("The band is silent. Check the master level and track controls.").foregroundStyle(Palette.amber).font(.callout).padding(.bottom,7)
                }
                if let error = player.error {
                    Text(error).foregroundStyle(Palette.amber).font(.callout).padding(.bottom,7)
                }
                HStack(alignment:.top,spacing:16) {
                    VStack(spacing:14) {
                        LiveChanges(player:player,showGuide:$guide,tight:tight)
                        ChartPaper(player:player,follow:$follow)
                    }.frame(maxWidth:.infinity)
                    if mixer {
                        MixingDesk(player:player).frame(width:narrow ? 230 : 272)
                    }
                }.padding(.horizontal,narrow ? 16 : 25).padding(.bottom,18)
                Rule()
                Transport(player:player,narrow:narrow).disabled(book.loading)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .sheet(isPresented:$leadSheet) { MelodyPanel(player:player,book:book) }
            .sheet(isPresented:$browser) {
                LibraryView(book:book,player:player).frame(width:620,height:560)
            }
            .sheet(isPresented:$guide) {
                GuitarGuide(player:player).frame(width:676,height:500)
            }
        }
    }
    private func header(narrow:Bool,tight:Bool) -> some View {
        HStack(spacing:16) {
            Vinyl().frame(width:tight ? 61 : 74,height:tight ? 61 : 74)
            VStack(alignment:.leading,spacing:6) {
                Overline("Learn jazz standards")
                HStack(spacing:8) {
                    Text(book.loading ? "Opening your library…" : title)
                        .font(.display(tight || narrow ? 30 : 38)).lineLimit(1).minimumScaleFactor(0.58)
                        .help(title)
                    SymbolButton(symbol:book.saved.contains(title) ? "star.fill" : "star",
                        title:book.saved.contains(title) ? "Remove favorite" : "Add favorite",selected:book.saved.contains(title)) {
                        book.star(title)
                    }.disabled(book.loading)
                }
            }
            Spacer(minLength:0)
            Button { leadSheet = true } label: {
                Label(player.head.isEmpty ? "Add melody" : "Melody",systemImage:"music.note")
            }.buttonStyle(ActionStyle()).disabled(book.loading)
            Button { browser = true } label: { Label("Library",systemImage:"books.vertical") }
                .buttonStyle(ActionStyle()).keyboardShortcut("f",modifiers:.command)
            SymbolButton(symbol:"slider.vertical.3",title:mixer ? "Hide mixer" : "Show mixer",selected:mixer) {
                mixer.toggle()
            }.keyboardShortcut("m",modifiers:[.command,.shift])
        }.padding(.horizontal,narrow ? 17 : 26).padding(.vertical,tight ? 16 : 23)
    }
}

private struct Vinyl: View {
    var body: some View {
        Canvas { context,size in
            let side = size.width
            let rect = CGRect(origin:.zero,size:size)
            let center = CGPoint(x:side/2,y:side/2)
            func ring(_ factor:Double) -> Path {
                Path(ellipseIn:rect.insetBy(dx:side*factor,dy:side*factor))
            }
            context.fill(ring(0.01),with:.conicGradient(Gradient(colors:[Palette.bg,Palette.line,Palette.bg,Palette.bg,
                Palette.raised,Palette.bg,Palette.line,Palette.bg,Palette.bg,Palette.raised,Palette.bg]),center:center))
            for i in 1...13 {
                context.stroke(ring(Double(i)*0.021),with:.color(i == 1 ? Palette.brass : Palette.muted.opacity(i%3 == 0 ? 0.23 : 0.12)),lineWidth:0.65)
            }
            context.fill(ring(0.302),with:.color(Palette.gold))
            context.stroke(ring(0.329),with:.color(Palette.bg.opacity(0.54)),lineWidth:0.55)
            context.fill(ring(0.462),with:.color(Palette.bg))
        }.accessibilityHidden(true)
    }
}

struct LiveChanges: View {
    @ObservedObject var player: StandardsPlayer
    @Binding var showGuide: Bool
    let tight: Bool
    private var chord: StandardEvent { player.chart.chord(player.beat) }
    private var next: StandardEvent? {
        let c = player.chart
        let i = c.index(at:player.beat)+1
        if i < c.events.count, c.events[i].b < player.bars.upperBound*4 { return c.events[i] }
        return player.repeating ? c.chord(player.first*4) : nil
    }
    var body: some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:6) {
                Text(player.countBeat == 0 ? "NOW" : "COUNT IN").font(.code(10)).tracking(1.7).foregroundStyle(Palette.gold)
                Text(player.countBeat == 0 ? chord.label(player.shift) : String(player.countBeat))
                    .font(.display(tight ? 36 : 42)).foregroundStyle(Palette.gold).lineLimit(1).minimumScaleFactor(0.42)
                Text(chord.formula.tones.map { chord.spelled($0,player.shift) }.joined(separator:"   "))
                    .font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.6)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"arrow.right").foregroundStyle(Palette.brass)
            VStack(alignment:.leading,spacing:7) {
                Eyebrow(text:"Next")
                Text(next?.label(player.shift) ?? "End").font(.display(28)).lineLimit(1).minimumScaleFactor(0.5)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Rectangle().fill(Palette.line).frame(width:1,height:67)
            Button { showGuide = true } label: {
                VStack(spacing:6) {
                    MiniShape(event:chord,shift:player.shift).frame(width:85,height:tight ? 53 : 64)
                    HStack(spacing:4) {
                        Text("Guitar").font(.system(size:11,weight:.medium))
                        Image(systemName:"arrow.up.right").font(.system(size:9))
                    }.foregroundStyle(Palette.muted)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open the fretboard and guide tones").accessibilityLabel("Guitar guide")
        }.padding(.horizontal,20).frame(maxWidth:.infinity).frame(height:tight ? 108 : 128)
        .background(LinearGradient(colors:[Palette.gold.opacity(0.088),.clear],startPoint:.leading,endPoint:.trailing))
        .framed()
    }
}

struct ChartPaper: View {
    @ObservedObject var player: StandardsPlayer
    @Binding var follow: Bool
    private var chart: StandardChart { player.chart }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                Text("Chord chart").font(.system(size:15,weight:.semibold))
                Text("\(player.bar+1) / \(chart.bars)").font(.code(11)).foregroundStyle(Palette.muted)
                Spacer()
                HStack(spacing:5) {
                    ForEach(0..<4) { i in
                        Capsule().fill((player.countBeat > 0 ? player.countBeat-1 : player.beat%4) == i ? Palette.gold : Palette.line)
                            .frame(width:13,height:5)
                    }
                }.accessibilityLabel("Beat \(player.beat%4+1)")
                SymbolButton(symbol:"scope",title:follow ? "Stop following the playhead" : "Follow the playhead",selected:follow) { follow.toggle() }
            }.padding(.horizontal,16).frame(height:50)
            Rule()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:6) {
                        ForEach(0..<chart.bars,id:\.self) { bar in
                            BarCell(chart:chart,bar:bar,beat:player.beat,shift:player.shift,
                                inLoop:player.length == 0 || player.bars.contains(bar),loopStart:player.length > 0 && player.first == bar,
                                loopEnd:player.length > 0 && player.bars.upperBound-1 == bar) {
                                    player.seek(bar)
                                }
                                .id(bar)
                                .contextMenu {
                                    Button("Start loop here") { player.setStart(bar) }
                                    Button("End loop here") { player.setEnd(bar) }.disabled(bar < player.first)
                                    Button("Whole chart") { player.region(0) }
                                }
                        }
                    }.padding(.horizontal,11)
                }
                .padding(.vertical,8)
                .onChange(of:player.bar/4) { row in
                    if follow { withAnimation(.easeOut(duration:0.22)) { proxy.scrollTo(row*4,anchor:.center) } }
                }
                .onChange(of:follow) { flag in if flag { proxy.scrollTo(player.bar,anchor:.center) } }
                .onChange(of:chart.title) { _ in proxy.scrollTo(player.bar,anchor:.center) }
            }
            Rule()
            HStack {
                Text("Click a bar to jump. Right-click to set a loop.").font(.system(size:11.5)).foregroundStyle(Palette.muted)
                Spacer()
                if player.length > 0 { Text("\(player.first+1)–\(player.bars.upperBound)").font(.code(11)).foregroundStyle(Palette.gold) }
            }.padding(.horizontal,15).frame(height:33)
        }.framed()
    }
}

private struct BarCell: View {
    let chart: StandardChart
    let bar: Int
    let beat: Int
    let shift: Int
    let inLoop: Bool
    let loopStart: Bool
    let loopEnd: Bool
    let select: () -> Void
    @State private var hover = false
    private var active: Bool { beat/4 == bar }
    private var events: [StandardEvent] {
        let start = bar*4
        return (start..<start+4).compactMap { b in
            let e = chart.chord(b)
            return b == start || (e.b == b && b != chart.events[0].b) ? e : nil
        }
    }
    private var description: String {
        events.map { "Beat \(max(1,$0.b-bar*4+1))  \($0.label(shift))" }.joined(separator:"  ·  ")
    }
    var body: some View {
        let list = events
        Button(action:select) {
            VStack(alignment:.leading,spacing:3) {
                HStack {
                    Text(String(format:"%02d",bar+1)).font(.code(10))
                    Spacer()
                    if loopStart || loopEnd { Image(systemName:"repeat").font(.system(size:10)) }
                }.foregroundStyle(active ? Palette.bg.opacity(0.8) : (loopStart || loopEnd ? Palette.gold : Palette.muted))
                if list.count < 3 {
                    HStack(spacing:6) {
                        ForEach(list,id:\.b) { e in chordText(e,list.count == 1 ? 20 : 16) }
                    }.frame(maxWidth:.infinity,alignment:.leading).frame(height:31)
                } else {
                    VStack(alignment:.leading,spacing:1) {
                        HStack { ForEach(Array(list.prefix(2)),id:\.b) { e in chordText(e,13) } }
                        HStack { ForEach(Array(list.dropFirst(2)),id:\.b) { e in chordText(e,13) } }
                    }.frame(maxWidth:.infinity,alignment:.leading).frame(height:31)
                }
                HStack(spacing:3) {
                    ForEach(0..<4) { i in
                        Capsule().fill(active ? Palette.bg.opacity(i == beat%4 ? 0.95 : 0.2) :
                            Palette.muted.opacity(list.contains(where: { $0.b == bar*4+i }) || i == 0 ? 0.4 : 0.09)).frame(height:2)
                    }
                }
            }.padding(.horizontal,10).padding(.vertical,9)
                .background(active ? Palette.gold : hover ? Palette.line : Palette.raised,in:RoundedRectangle(cornerRadius:7))
                .opacity(inLoop ? 1 : 0.43).contentShape(Rectangle())
        }.buttonStyle(.plain).help(description).onHover { hover = $0 }
            .accessibilityLabel("Bar \(bar+1), \(description)")
    }
    private func chordText(_ event: StandardEvent,_ size: CGFloat) -> some View {
        Text(event.label(shift)).font(.system(size:size,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.53)
            .foregroundStyle(active ? Palette.bg.opacity(chart.chord(beat).b == event.b ? 1 : 0.58) : Palette.ink)
    }
}
