import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct LibraryView: View {
    @ObservedObject var book: SongBook
    let player: StandardsPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var filter = 0
    @State private var query = ""
    @State private var credits = false
    @FocusState private var search: Bool
    private var list: [StandardChart] {
        let charts: [StandardChart]
        switch filter {
        case 1: charts = book.charts.filter { book.saved.contains($0.title) }
        case 2: charts = book.recent.compactMap { title in book.charts.first(where: { $0.title == title }) }
        default: charts = book.charts
        }
        let words = query.split(whereSeparator:\.isWhitespace).map(String.init)
        return words.isEmpty ? charts : charts.filter { chart in words.allSatisfy { chart.title.localizedStandardContains($0) } }
    }
    func open(_ c: StandardChart) { book.select(c,player:player); dismiss() }
    var body: some View {
        let results = list
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Text("Chart library").font(.display(29))
                Text("\(results.count.formatted())").font(.code(13)).foregroundStyle(Palette.gold)
                Spacer()
                SymbolButton(symbol:"xmark",title:"Close library") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Search by title",text:$query).textFieldStyle(.plain).focused($search)
                    .onSubmit { if let first = results.first { open(first) } }
                if !query.isEmpty { Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
            }.padding(11).framed(8)
            Picker("Show",selection:$filter) {
                Text("All charts").tag(0); Text("Favorites").tag(1); Text("Recent").tag(2)
            }.labelsHidden().pickerStyle(.segmented)
            if book.loading { ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity) }
            else if results.isEmpty {
                Text(query.isEmpty && filter == 1 ? "Star a chart to keep it here." : query.isEmpty ? "Open a chart to see it here." : "No matching charts.")
                    .foregroundStyle(Palette.muted).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing:0) {
                        ForEach(results) { chart in
                            let star = book.saved.contains(chart.title)
                            HStack(spacing:8) {
                                SymbolButton(symbol:star ? "star.fill" : "star",title:star ? "Remove favorite" : "Add favorite",selected:star) { book.star(chart.title) }
                                Button { open(chart) } label: {
                                    HStack {
                                        Text(chart.title).lineLimit(1).font(.system(size:14,weight:.medium)).foregroundStyle(chart.title == player.chart.title ? Palette.gold : Palette.ink)
                                        Spacer()
                                        Text("\(chart.bars) bars").font(.code(11)).foregroundStyle(Palette.muted)
                                        Image(systemName:"chevron.right").font(.caption).foregroundStyle(Palette.muted)
                                    }.padding(.horizontal,7).frame(height:38).contentShape(Rectangle())
                                }.buttonStyle(NavButtonStyle())
                            }
                            Rule()
                        }
                    }
                }.id("\(filter)"+query)
            }
            if let message = book.message { Text(message).font(.caption).foregroundStyle(Palette.muted) }
            HStack {
                Button("Import library…") { book.importFromDisk(player:player) }.buttonStyle(ActionStyle()).disabled(book.loading)
                Spacer()
                Button("About the music") { credits.toggle() }.buttonStyle(.plain).foregroundStyle(Palette.gold)
                    .popover(isPresented:$credits) {
                        VStack(alignment:.leading,spacing:10) {
                            Text("Chart & sound credits").font(.display(21))
                            Text("Wes plays local charts and original practice studies. The 4/4 arrangements use chord symbols and any MIDI melodies you attach. Your FretFoundry library uses adapted Real Book annotations from ChoCo by de Berardinis and colleagues.")
                            Link("ChoCo  ·  CC BY 4.0",destination:URL(string:"https://github.com/smashub/choco")!)
                            Link("Attribution license",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                            Link("TinySoundFont  ·  Bernhard Schelling",destination:URL(string:"https://github.com/schellingb/TinySoundFont")!)
                            Link("GeneralUser GS  ·  S. Christian Collins",destination:URL(string:"https://schristiancollins.com/generaluser")!)
                        }.padding(22).frame(width:363).background(Palette.panel)
                    }
            }
        }.padding(25).frame(maxWidth:.infinity,maxHeight:.infinity).background(Palette.bg)
            .foregroundStyle(Palette.ink).tint(Palette.gold).onAppear { search = true }
    }
}
