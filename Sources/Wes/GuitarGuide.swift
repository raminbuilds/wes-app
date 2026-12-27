import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

@MainActor private enum Fingerings {
    static var cache: [StandardEvent:[CompShape]] = [:]
    static func choices(_ e: StandardEvent,_ shift:Int) -> [CompShape] {
        let id = StandardEvent(0,(e.r+shift+120)%12,e.q,bass:e.s.map { ($0+shift+120)%12 })
        if let cached = cache[id] { return cached }
        let shapes = CompShape.options(for:id,shift:0)
        cache[id] = shapes
        return shapes
    }
}

struct MiniShape: View {
    let event: StandardEvent
    let shift: Int
    var index = 0
    var body: some View {
        let shapes = Fingerings.choices(event,shift)
        if shapes.isEmpty {
            Image(systemName:"guitars").font(.title).foregroundStyle(Palette.gold)
        } else {
            let shape = shapes[index%shapes.count]
            Canvas { ctx,size in
                let x = size.width*0.235, dx = size.width*0.136, dy = size.height*0.15, y = size.height*0.21
                let r = min(dx,dy)*0.43
                var grid = Path()
                for i in 0..<6 {
                    let f = Double(i)
                    grid.move(to:.init(x:x+dx*f,y:y)); grid.addLine(to:.init(x:x+dx*f,y:y+5*dy))
                    grid.move(to:.init(x:x,y:y+dy*f)); grid.addLine(to:.init(x:x+5*dx,y:y+dy*f))
                }
                ctx.stroke(grid,with:.color(Palette.muted.opacity(0.57)),lineWidth:0.8)
                let label = Text("\(shape.first)").font(.code(min(15,dy))).foregroundColor(Palette.muted)
                ctx.draw(label,at:.init(x:x*0.44,y:y+dy/2))
                for i in 0..<6 {
                    let fret = shape.frets[i], xx = x+Double(i)*dx
                    if fret < 0 {
                        ctx.draw(Text("×").font(.system(size:min(16,dy+1))).foregroundColor(Palette.muted),at:.init(x:xx,y:y*0.4))
                    } else {
                        let yy = y+(Double(fret-shape.first)+0.5)*dy
                        let root = (GuitarTuning.all[0].notes[i]+fret)%12 == (event.r+shift+12)%12
                        ctx.fill(Path(ellipseIn:CGRect(x:xx-r,y:yy-r,width:2*r,height:2*r)),with:.color(root ? Palette.gold : Palette.ink))
                    }
                }
            }.accessibilityLabel(shape.frets.map { $0 < 0 ? "muted" : String($0) }.joined(separator:", "))
        }
    }
}

struct GuitarGuide: View {
    @ObservedObject var player: StandardsPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var guides = false
    private var e: StandardEvent { player.chart.chord(player.beat) }
    private var shapes: [CompShape] { Fingerings.choices(e,player.shift) }
    private var notes: Set<Int> {
        let tones = guides ? e.formula.tones.filter { [3,4,5,9,10,11].contains($0) } : e.formula.tones
        let pcs = Set(tones.map { (e.r+player.shift+$0+12)%12 })
        return Set((40...76).filter { pcs.contains($0%12) })
    }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:20) {
                MiniShape(event:e,shift:player.shift,index:index).frame(width:144,height:122)
                VStack(alignment:.leading,spacing:7) {
                    Overline("Bar \(player.bar+1) · Standard tuning")
                    Text(e.label(player.shift)).font(.display(31))
                    if !shapes.isEmpty {
                        Text("E → e   "+shapes[index%shapes.count].frets.map { $0 < 0 ? "×" : String($0) }.joined(separator:"  ")).font(.code(13))
                        Button("Next voicing") { index = (index+1)%shapes.count }.buttonStyle(.plain)
                            .foregroundStyle(Palette.gold).disabled(shapes.count<2)
                    } else { Text("Use the chord tones below.").foregroundStyle(Palette.muted) }
                }
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
            }
            HStack {
                Text(e.formula.tones.map { e.spelled($0,player.shift) }.joined(separator:"   ")).font(.code(14))
                Spacer()
                Toggle("Guide tones only",isOn:$guides)
            }
            let labels = Dictionary(e.formula.tones.map { ((e.r+player.shift+$0+12)%12,e.spelled($0,player.shift)) },uniquingKeysWith:{ a,_ in a })
            Fretboard(highlighted:notes,markedRoot:(e.r+player.shift+12)%12,spellings:labels)
            HStack {
                Button(player.playing ? "Pause" : "Play") { player.toggle() }.buttonStyle(ActionStyle(prominent:true)).keyboardShortcut(.space,modifiers:[])
                Text("Gold marks the root. × means mute.").font(.caption).foregroundStyle(Palette.muted)
            }
        }.padding(22).background(Palette.panel).foregroundStyle(Palette.ink).tint(Palette.gold)
    }
}
