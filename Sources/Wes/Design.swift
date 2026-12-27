import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

enum Palette {
    static func rgb(_ hex: Int) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 255)/255, green: Double((hex >> 8) & 255)/255,
              blue: Double(hex & 255)/255, opacity:1)
    }
    static let bg = rgb(0x0a0a0a)
    static let sidebar = rgb(0x0f0f0f)
    static let panel = rgb(0x151514)
    static let raised = rgb(0x20201f)
    static let line = rgb(0x32312e)
    static let ink = rgb(0xf5f0e6)
    static let muted = rgb(0xb1ada5)
    static let gold = rgb(0xd4a63a)
    static let amber = rgb(0xf28f6a)
    static let brass = rgb(0x867043)
}
extension Font {
    static func display(_ size: CGFloat) -> Font { .custom("Georgia", size:size) }
    static func italicDisplay(_ size: CGFloat) -> Font { .custom("Georgia-Italic", size:size) }
    static func code(_ size: CGFloat) -> Font { .system(size:size,weight:.medium,design:.monospaced) }
}

struct FrameBox: ViewModifier {
    var radius: CGFloat = 13
    func body(content: Content) -> some View {
        content.background(Palette.panel, in: RoundedRectangle(cornerRadius:radius))
            .overlay(RoundedRectangle(cornerRadius:radius).strokeBorder(Palette.line,lineWidth:1))
    }
}
extension View {
    func framed(_ radius: CGFloat = 13) -> some View { modifier(FrameBox(radius:radius)) }
}
struct Rule: View {
    var body: some View { Rectangle().fill(Palette.line).frame(height:1) }
}
struct Overline: View {
    let value: String
    init(_ value: String) { self.value = value }
    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(Palette.gold).frame(width:18,height:1)
            Text(value.uppercased()).font(.system(size:10,weight:.semibold)).tracking(2).foregroundStyle(Palette.gold)
        }
    }
}
struct SymbolButton: View {
    let symbol: String
    let title: String
    var selected = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:14, weight:.medium))
                .frame(width:31,height:31)
                .foregroundStyle(selected || hover ? Palette.gold : Palette.ink)
                .background(selected ? Palette.gold.opacity(0.11) : (hover ? Palette.raised : Color.clear),in: RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.accessibilityLabel(title).help(title)
    }
}
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .framed()
    }
}

struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(1.6).foregroundStyle(Palette.muted)
    }
}

struct ActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 15).padding(.vertical, 10)
            .foregroundStyle(prominent ? Palette.bg : Palette.ink)
            .background(prominent ? Palette.gold : Palette.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(prominent ? Color.clear : Palette.line))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.72 : 1)
    }
}

struct Meter: View {
    let level: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule().fill(level > -3 ? Palette.amber : Palette.gold)
                    .frame(width: geo.size.width * max(0, min(1, (level + 60) / 60)))
            }
        }.frame(height: 5)
    }
}

struct CentsScale: View {
    let cents: Double
    let active: Bool
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 5).fill(Palette.gold.opacity(0.13))
                    .frame(width: width * 0.10, height: 43)
                    .offset(x: width * 0.45, y: 0)
                ForEach(0...20, id: \.self) { i in
                    let major = i % 5 == 0
                    Rectangle().fill(i == 10 ? Palette.gold : Palette.muted.opacity(major ? 0.9 : 0.4))
                        .frame(width: 1, height: major ? 28 : 15)
                        .offset(x: width * Double(i) / 20, y: major ? 8 : 15)
                }
                ForEach([-50, -25, 0, 25, 50], id: \.self) { v in
                    Text(v > 0 ? "+\(v)" : "\(v)")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.muted)
                        .position(x: min(width-12, max(12, width * Double(v+50)/100)), y: 55)
                }
                if active {
                    Capsule().fill(abs(cents) <= 5 ? Palette.gold : Palette.amber)
                        .frame(width: 3, height: 39)
                        .position(x: min(width-2, max(2, width * (max(-50, min(50, cents))+50)/100)), y: 20)
                }
            }
        }.frame(height: 66)
    }
}

struct FretDiagram: View {
    let chord: Chord
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let left = w * 0.13, right = w * 0.87
            let top = h * 0.16, bottom = h * 0.88
            let dx = (right-left)/5, dy = (bottom-top)/4
            ZStack(alignment: .topLeading) {
                ForEach(0..<6) { s in
                    Rectangle().fill(Palette.muted.opacity(0.8))
                        .frame(width: 1.2, height: bottom-top)
                        .offset(x: left + CGFloat(s)*dx, y: top)
                }
                ForEach(0..<5) { f in
                    Rectangle().fill(f == 0 ? Palette.ink : Palette.muted.opacity(0.5))
                        .frame(width: right-left, height: f == 0 ? 4 : 2)
                        .offset(x: left, y: top + CGFloat(f)*dy)
                }
                // A shared index finger across a fret represents a barre.
                if let barreFret = chord.frets.indices.first(where: { chord.fingers[$0] == 1 && chord.frets[$0] > 0 }).map({ chord.frets[$0] }) {
                    let strings = chord.frets.indices.filter { chord.fingers[$0] == 1 && chord.frets[$0] == barreFret }
                    if let first = strings.first, let last = strings.last, last > first {
                        Capsule().fill(Palette.gold.opacity(0.75))
                            .frame(width: CGFloat(last-first)*dx, height: min(dx*0.42, dy*0.4))
                            .offset(x: left + CGFloat(first)*dx, y: top + (CGFloat(barreFret)-0.5)*dy - min(dx*0.42, dy*0.4)/2)
                    }
                }
                ForEach(0..<6) { s in
                    let fret = chord.frets[s]
                    let x = left + CGFloat(s)*dx
                    if fret <= 0 {
                        Text(fret == 0 ? "○" : "×")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(fret == 0 ? Palette.gold : Palette.muted)
                            .position(x: x, y: top * 0.48)
                    } else {
                        Circle().fill(Palette.gold)
                            .frame(width: min(dx*0.68, dy*0.65), height: min(dx*0.68, dy*0.65))
                            .overlay(Text("\(chord.fingers[s])").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.bg))
                            .position(x: x, y: top + (CGFloat(fret)-0.5)*dy)
                    }
                    Text(["E","A","D","G","B","e"][s])
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.muted).position(x: x, y: bottom + h*0.075)
                }
            }
        }.frame(height: 275)
        .accessibilityLabel("Fret diagram for \(chord.name)")
    }
}

struct SectionHeading: View {
    let index: String
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Overline(index.components(separatedBy:" / ").last ?? index)
            Text(title).font(.display(36)).foregroundStyle(Palette.ink)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
