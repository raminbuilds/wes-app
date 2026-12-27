import AppKit
import SwiftUI

struct NotebookEntry:Identifiable,Codable {
    var id = UUID()
    var title = ""
    var folder = "Notebook"
    var tags = ""
    var body = Data()
    var media:[NoteMedia]?
    var plain = ""
    var modified = Date()
    var labels:[String] { tags.split { $0 == "," || $0 == "#" }.map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty } }
}

@MainActor final class Notebook:ObservableObject {
    @Published var entries = [NotebookEntry]()
    @Published var selected:UUID?
    @Published var error = ""
    let root:URL
    init(root:URL = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Wes/Notes")) {
        self.root = root
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            for file in try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) where file.pathExtension == "json" {
                do { entries.append(try JSONDecoder().decode(NotebookEntry.self,from:Data(contentsOf:file))) }
                catch { self.error = "One file could not be read. It was left in Notes." }
            }
            entries.sort { $0.modified > $1.modified }
            selected = entries.first?.id
        } catch { self.error = error.localizedDescription }
    }
    var folders:[String] { Set(entries.map(\.folder)+["Notebook"]).sorted() }
    func assets(_ id:UUID)->URL { root.appendingPathComponent("Attachments").appendingPathComponent(id.uuidString) }
    func file(_ id:UUID)->URL { root.appendingPathComponent(id.uuidString+".json") }
    func edit(_ id:UUID,_ change:(inout NotebookEntry)->Void) {
        guard let i = entries.firstIndex(where:{$0.id == id}) else { return }
        var entry = entries[i]
        change(&entry); entry.modified = Date(); entries[i] = entry
        do { try JSONEncoder().encode(entry).write(to:file(id),options:.atomic) }
        catch { self.error = "Couldn’t save. " + error.localizedDescription }
    }
    func add(_ folder:String) {
        let n = NotebookEntry(folder:folder)
        entries.insert(n,at:0); selected = n.id; edit(n.id){ _ in }
    }
    func remove(_ id:UUID) {
        do {
            try FileManager.default.trashItem(at:file(id),resultingItemURL:nil)
            entries.removeAll { $0.id == id }; selected = entries.first?.id
            if FileManager.default.fileExists(atPath:assets(id).path) {try FileManager.default.trashItem(at:assets(id),resultingItemURL:nil)}
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor final class TypeTools:ObservableObject {
    weak var view:NSTextView?
    var manuscript:SerifTextView? {view as? SerifTextView}
    static func serif(_ size:CGFloat)->NSFont { NSFont(name:"TimesNewRomanPSMT",size:size) ?? NSFont(name:"Georgia",size:size)! }
    func apply(_ trait:NSFontTraitMask? = nil, size:CGFloat? = nil, underline:Bool = false) {
        guard let v = view,let storage = v.textStorage else { return }
        v.window?.makeFirstResponder(v)
        let range = v.selectedRange(), fm = NSFontManager.shared
        let base = range.length == 0 ? v.typingAttributes : storage.attributes(at:range.location,effectiveRange:nil)
        let remove = fm.traits(of:base[.font] as? NSFont ?? Self.serif(18)).contains(trait ?? [])
        let lined = (base[.underlineStyle] as? Int ?? 0) > 0
        func style(_ attrs:[NSAttributedString.Key:Any])->[NSAttributedString.Key:Any] {
            var a = attrs
            var f = a[.font] as? NSFont ?? Self.serif(18)
            if let size { f = fm.convert(f,toSize:size) }
            if let trait { f = remove ? fm.convert(f,toNotHaveTrait:trait) : fm.convert(f,toHaveTrait:trait) }
            if underline { a[.underlineStyle] = lined ? 0 : NSUnderlineStyle.single.rawValue }
            a[.font] = f
            return a
        }
        if range.length == 0 { v.typingAttributes = style(base); return }
        guard v.shouldChangeText(in:range,replacementString:nil) else { return }
        let old = NSAttributedString(attributedString:storage)
        storage.beginEditing()
        old.enumerateAttributes(in:range) { a,r,_ in storage.setAttributes(style(a),range:r) }
        storage.endEditing()
        v.didChangeText(); v.setSelectedRange(range)
    }
}

struct Manuscript:NSViewRepresentable {
    let entry:NotebookEntry
    let store:Notebook
    let tools:TypeTools
    let session:IdeaSession
    func makeNSView(context:Context)->NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        let v = SerifTextView(frame:NSRect(x:0,y:0,width:400,height:200))
        v.root=store.assets(entry.id)
        v.session=session
        v.report={ [weak store] message in store?.error=message }
        v.isRichText = true; v.importsGraphics = false; v.allowsUndo = true; v.drawsBackground = false
        v.isVerticallyResizable = true; v.isHorizontallyResizable = false; v.autoresizingMask = [.width]
        v.textContainer?.widthTracksTextView = true
        v.textContainer?.containerSize = NSSize(width:400,height:CGFloat.greatestFiniteMagnitude)
        v.textContainerInset = NSSize(width:16,height:14)
        v.font = TypeTools.serif(18); v.textColor = .white; v.insertionPointColor = .systemYellow
        let id=entry.id
        do {
            let content=try NoteDocument.load(entry,root:v.root)
            if content.length>0 { v.textStorage?.setAttributedString(content) }
            v.saveBody={ [weak store] text in
                guard let store,var snapshot=store.entries.first(where:{$0.id == id}) else {return}
                do {
                    try NoteDocument.save(text,into:&snapshot)
                    store.edit(id) { $0=snapshot }
                } catch {store.error=error.localizedDescription}
            }
        } catch {
            v.isEditable=false
            DispatchQueue.main.async {store.error=error.localizedDescription}
        }
        v.registerForDraggedTypes(v.registeredDraggedTypes+[.fileURL,.png,.tiff])
        scroll.documentView = v; tools.view = v
        return scroll
    }
    static func dismantleNSView(_ scroll:NSScrollView,coordinator:()) {
        if let view=scroll.documentView as? SerifTextView {
            if view.session?.editor === view { view.session?.stop() }
            view.stopPlayback()
        }
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {}
}

struct NotesPage:View {
    @ObservedObject var store:Notebook
    let input:GuitarInput
    @Binding var setup:Bool
    @StateObject private var session = IdeaSession()
    @StateObject private var tools = TypeTools()
    @State private var query = ""
    @State private var folder = ""
    @State private var move = false
    @State private var confirm = false
    @State private var tag = ""
    var current:NotebookEntry? { store.entries.first { $0.id == store.selected } }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Notes").font(.display(36))
                Spacer()
                Text("Saved on this Mac").font(.callout).foregroundStyle(Palette.muted)
                Button("New note") { session.stop(); query = ""; tag = ""; store.add(current?.folder ?? "Notebook") }.buttonStyle(ActionStyle(prominent:true)).keyboardShortcut("n",modifiers:[.command,.shift])
            }
            if !store.error.isEmpty { HStack { Text(store.error).foregroundStyle(Palette.amber); Button("Dismiss"){store.error=""} } }
            HStack(alignment:.top,spacing:16) {
                directory.frame(width:221)
                if let n = current { editor(n).id(n.id) }
                else {
                    VStack(spacing:14) {
                        Image(systemName:"square.and.pencil").font(.largeTitle).foregroundStyle(Palette.gold)
                        Text("Your practice journal").font(.display(26))
                        Text("Keep a set list, a chord shape or a reminder for rehearsal.").multilineTextAlignment(.center).foregroundStyle(Palette.muted)
                        Button("Write a note") { store.add("Notebook") }.buttonStyle(ActionStyle())
                    }.padding(25).frame(maxWidth:.infinity,maxHeight:.infinity).framed()
                }
            }
        }.padding(24)
    }
    var directory:some View {
        VStack(alignment:.leading,spacing:13) {
            TextField("Search notes",text:$query).textFieldStyle(.plain).padding(10).framed(8)
            Menu(tag.isEmpty ? "All tags" : "#"+tag) {
                Button("All tags") { tag = "" }
                ForEach(Set(store.entries.flatMap(\.labels)).sorted(),id:\.self) { label in Button("#"+label) { tag = label } }
            }
            ScrollView {
                let filtered = store.entries.filter { n in
                    (tag.isEmpty || n.labels.contains(tag)) && (query.isEmpty || [n.title,n.plain,n.tags,n.folder].joined(separator:" ").localizedStandardContains(query))
                }
                if filtered.isEmpty { Text(store.entries.isEmpty ? "Your folders appear here." : "No matching notes").foregroundStyle(Palette.muted).padding(.vertical) }
                ForEach(store.folders,id:\.self) { f in
                    let list = filtered.filter { $0.folder == f }
                    if !list.isEmpty {
                        VStack(alignment:.leading,spacing:5) {
                            Label(f,systemImage:"folder").foregroundStyle(Palette.gold).font(.headline).padding(8)
                            ForEach(list) { n in
                                Button { if n.id != store.selected { session.stop(); store.selected = n.id } } label: {
                                    VStack(alignment:.leading,spacing:5) {
                                        Text(n.title.isEmpty ? "Untitled" : n.title).font(.display(17)).lineLimit(1)
                                        Text(n.plain.isEmpty ? "Empty note" : n.plain).foregroundStyle(Palette.muted).lineLimit(1)
                                        if !n.labels.isEmpty { Text(n.labels.map{"#"+$0}.joined(separator:"  ")).font(.caption).foregroundStyle(Palette.gold).lineLimit(1) }
                                    }.padding(9).frame(maxWidth:.infinity,alignment:.leading)
                                        .background(store.selected == n.id ? Palette.gold.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:7))
                                }.buttonStyle(NavButtonStyle())
                            }
                        }.padding(7).framed().padding(.bottom,6)
                    }
                }
            }
        }
    }
    func editor(_ n:NotebookEntry)->some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Menu {
                    ForEach(store.folders,id:\.self) { name in Button(name) { store.edit(n.id){$0.folder = name} } }
                    Divider()
                    Button("New folder…") { folder = ""; move = true }
                } label: { Label(n.folder,systemImage:"folder").lineLimit(1) }.frame(maxWidth:216).popover(isPresented:$move) {
                    VStack { TextField("Folder name",text:$folder)
                        Button("Create and move note") {
                            store.edit(n.id){$0.folder = folder.trimmingCharacters(in:.whitespacesAndNewlines)}; move = false
                        }.disabled(folder.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).keyboardShortcut(.defaultAction)
                    }.padding(18).frame(width:245)
                }
                Spacer()
                SymbolButton(symbol:"trash",title:"Move note to Trash") { confirm = true }.disabled(session.recording || session.waiting)
                    .confirmationDialog("Move this note to Trash?",isPresented:$confirm) {
                        Button("Move to Trash",role:.destructive) { store.remove(n.id) }
                    }
            }.padding(.bottom,12)
            TextField("Untitled",text:Binding(get:{n.title},set:{ value in store.edit(n.id){$0.title = value} })).font(.display(29)).textFieldStyle(.plain)
            TextField("Tags, separated by commas",text:Binding(get:{n.tags},set:{value in store.edit(n.id){$0.tags = value}})).textFieldStyle(.plain).foregroundStyle(Palette.gold).padding(.vertical,11)
            Rule()
            HStack(spacing:8) {
                Menu("Style") {
                    Button("Title") { tools.apply(size:34) }; Button("Heading") { tools.apply(size:26) }
                    Button("Subheading") { tools.apply(size:21) }; Button("Body") { tools.apply(size:18) }
                }.fixedSize()
                Menu("Size") { ForEach([12,14,16,18,20,22,24,28,32,36,42,48],id:\.self) { i in Button("\(i) pt"){tools.apply(size:CGFloat(i))} } }.fixedSize()
                SymbolButton(symbol:"bold",title:"Bold") { tools.apply(.boldFontMask) }
                SymbolButton(symbol:"italic",title:"Italic") { tools.apply(.italicFontMask) }
                SymbolButton(symbol:"underline",title:"Underline") { tools.apply(underline:true) }
            }.padding(.vertical,8).disabled(session.recording || session.waiting)
            Rule()
            IdeaBar(session:session,input:input,tools:tools,setup:$setup)
            Rule()
            Manuscript(entry:n,store:store,tools:tools,session:session)
                .padding(.horizontal,-18).frame(maxWidth:.infinity,maxHeight:.infinity)
            Rule()
            Text((n.media ?? []).isEmpty ? "Drop a file here or paste a screenshot with ⌘V." : "Drag to move  ·  Click audio to play  ·  Right-click for options")
                .font(.caption).foregroundStyle(Palette.muted).padding(.top,9)
        }.padding(19).framed()
    }
}
