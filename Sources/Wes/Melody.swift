import SwiftUI
import AudioToolbox
import UniformTypeIdentifiers
#if canImport(MusicCore)
import MusicCore
#endif

struct HeadFile: Codable {
    var source:String
    var track:[HeadNote]
    var shift = 0
    var offset = 0.0
    var notes:[HeadNote] { track.map { HeadNote($0.beat+offset,$0.length,$0.note+shift,$0.velocity) } }
}

enum HeadFiles {
    static func url(_ title:String) -> URL {
        let name = Data(title.utf8).base64EncodedString().replacingOccurrences(of:"/",with:"_")
        var u = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Wes/Melodies")
        for i in stride(from:0,to:name.count,by:128) { u.appendPathComponent(String(name.dropFirst(i).prefix(128))) }
        return u.appendingPathComponent("head.json")
    }
    static func read(_ title:String) -> HeadFile? {
        guard let data = try? Data(contentsOf:url(title)) else { return nil }
        return try? JSONDecoder().decode(HeadFile.self,from:data)
    }
    static func save(_ file:HeadFile,_ title:String) throws {
        let dest = url(title)
        try FileManager.default.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(file).write(to:dest,options:.atomic)
    }
    static func tracks(_ url:URL) throws -> [[HeadNote]] {
        guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) < 8_000_000 else { throw StudioError.diagnostic("Select a smaller MIDI file.") }
        func check(_ status: OSStatus) throws {
            if status != noErr { throw NSError(domain: "Wes.MIDI", code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Could not read MIDI file (\(status))."]) }
        }
        var sequence: MusicSequence?
        try check(NewMusicSequence(&sequence))
        guard let sequence else { return [] }
        defer { DisposeMusicSequence(sequence) }
        try check(MusicSequenceFileLoad(sequence, url as CFURL, .midiType, []))
        var tracks: UInt32 = 0
        try check(MusicSequenceGetTrackCount(sequence, &tracks))
        var parts: [[HeadNote]] = []
        for index in 0..<tracks {
            var track: MusicTrack?
            try check(MusicSequenceGetIndTrack(sequence, index, &track))
            guard let track else { continue }
            var iterator: MusicEventIterator?
            try check(NewMusicEventIterator(track, &iterator))
            guard let iterator else { continue }
            defer { DisposeMusicEventIterator(iterator) }
            var events: [Int:[HeadNote]] = [:]
            var has: DarwinBoolean = false
            try check(MusicEventIteratorHasCurrentEvent(iterator, &has))
            while has.boolValue {
                var time: MusicTimeStamp = 0
                var type: MusicEventType = 0
                var data: UnsafeRawPointer?
                var size: UInt32 = 0
                try check(MusicEventIteratorGetEventInfo(iterator, &time, &type, &data, &size))
                if type == kMusicEventType_MIDINoteMessage, let data, size >= MemoryLayout<MIDINoteMessage>.size {
                    let note = data.loadUnaligned(as: MIDINoteMessage.self)
                    if note.channel != 9 && note.velocity > 0 && time.isFinite && time >= 0 && time < 16384 && note.duration.isFinite {
                        events[Int(note.channel),default:[]].append(HeadNote(time,min(128,max(0.04,Double(note.duration))),Int(note.note),Int(note.velocity)))
                    }
                }
                try check(MusicEventIteratorNextEvent(iterator))
                try check(MusicEventIteratorHasCurrentEvent(iterator, &has))
            }
            for channel in events.keys.sorted() {
                if let line = events[channel], !line.isEmpty { parts.append(line.sorted { $0.beat < $1.beat }) }
            }
        }
        return parts
    }
    static func single(_ line:[HeadNote]) -> Bool {
        zip(line,line.dropFirst()).allSatisfy { $1.beat-$0.beat > 0.015 }
    }
}
struct MelodyPanel:View {
    @ObservedObject var player:StandardsPlayer
    let book:SongBook
    @Environment(\.dismiss) var dismiss
    @State private var tracks:[[HeadNote]] = []
    @State private var track = 0
    @State private var source = ""
    @State private var shift = 0
    @State private var offset = 0.0
    @State private var message = ""
    @State private var unlink = false
    @State private var importing = false
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack { Overline("Melody"); Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
            Text(player.chart.title).font(.display(29)).lineLimit(2)
            Text(HeadFiles.read(player.chart.title)?.source ?? (player.head.isEmpty ? "Backing only. Attach the head from your own MIDI file." : "Original Wes study")).foregroundStyle(Palette.muted)
            HStack {
                Picker("Lead",selection:Binding(get:{player.mix.strips[3].patch},set:{player.patch(.horn,$0)})) {
                    ForEach(BandPart.horn.patches.indices,id:\.self) { i in Text(BandPart.horn.patches[i].name).tag(i) }
                }
                Toggle("Mute melody",isOn:Binding(get:{player.mix.strips[3].muted},set:{ player.mix.strips[3].muted = $0; player.mix.strips[3].solo = false })).toggleStyle(.switch)
            }
            Rule()
            HStack {
                Button("Choose MIDI…") { choose(false) }.buttonStyle(ActionStyle(prominent:true))
                Button("Match files by title…") { choose(true) }.buttonStyle(ActionStyle())
                if importing { ProgressView().controlSize(.small) }
            }.disabled(importing)
            Text("Batch import adds single-line files named after a chart. Existing heads are kept. For a full arrangement, choose one file and select its melody track.").font(.callout).foregroundStyle(Palette.muted)
            if tracks.indices.contains(track) {
                let line = tracks[track]
                Picker("Track",selection:$track) {
                    ForEach(tracks.indices,id:\.self) { i in Text("\(i+1)  ·  \(tracks[i].count) notes  ·  \(HeadFiles.single(tracks[i]) ? "Single line" : "Chords")").tag(i) }
                }
                Text(line.prefix(10).map { Music.name($0.note+shift) }.joined(separator:"   ")).font(.code(12)).foregroundStyle(Palette.gold)
                HStack {
                    Stepper("Offset \(offset,specifier:"%+.1f") beats",value:$offset,in:-2048...2048,step:0.5)
                    Stepper("Key \(shift) semitones",value:$shift,in:-24...24)
                }
                let fits = line.filter { $0.beat+offset >= 0 && $0.beat+offset < Double(player.chart.bars*4) }.count
                Text("\(fits) of \(line.count) notes start inside the chart. Negative offsets skip an intro.").font(.callout)
                Button("Save melody") {
                    do {
                        try HeadFiles.save(HeadFile(source:source,track:line,shift:shift,offset:offset),player.chart.title)
                        player.mix.strips[3].muted = false; player.refreshHead(); dismiss()
                    } catch { message = error.localizedDescription }
                }.buttonStyle(ActionStyle(prominent:true)).disabled(!HeadFiles.single(line) || fits == 0)
            }
            if HeadFiles.read(player.chart.title) != nil {
                Button("Remove attached melody…") {unlink=true}
                    .confirmationDialog("Move this melody to Trash? Your original MIDI stays in place.",isPresented:$unlink) {
                        Button("Move to Trash",role:.destructive) {
                            do {
                                try FileManager.default.trashItem(at:HeadFiles.url(player.chart.title),resultingItemURL:nil)
                                player.refreshHead(); dismiss()
                            } catch { message=error.localizedDescription }
                        }
                    }
            }
            if !message.isEmpty { Text(message).foregroundStyle(Palette.gold) }
        }.padding(26).frame(width:540).background(Palette.bg).onAppear {
            if let f = HeadFiles.read(player.chart.title) { tracks = [f.track]; source = f.source; shift = f.shift; offset = f.offset }
        }
    }
    func choose(_ batch:Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["mid","midi"].compactMap { UTType(filenameExtension:$0) }
        panel.allowsMultipleSelection = batch
        guard panel.runModal() == .OK, let url = panel.url else { return }
        message = ""
        if batch {
            let titles = book.charts.map(\.title), urls = panel.urls
            importing = true
            Task {
                let count = await Task.detached {
                    var added = 0
                    for u in urls {
                        let name = u.deletingPathExtension().lastPathComponent
                        guard let title = titles.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }),
                            HeadFiles.read(title) == nil, let lines = try? HeadFiles.tracks(u),lines.count == 1, HeadFiles.single(lines[0]) else { continue }
                        do { try HeadFiles.save(HeadFile(source:u.lastPathComponent,track:lines[0]),title); added += 1 } catch { continue }
                    }
                    return added
                }.value
                player.refreshHead(); importing = false; message = "Added \(count) melodies. Skipped \(urls.count-count) files."
            }
        } else {
            do {
                let lines = try HeadFiles.tracks(url)
                tracks = lines; track = lines.firstIndex(where:HeadFiles.single) ?? 0; source = url.lastPathComponent; shift = 0; offset = 0
                if lines.isEmpty { message = "No pitched tracks found." }
            } catch { message = error.localizedDescription }
        }
    }
}
