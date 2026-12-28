import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

@MainActor private final class NoteDrag:NSObject,NSDraggingSource {
    weak var view:SerifTextView?
    var index=0
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation {
        context == .withinApplication ? [.copy,.move] : .copy
    }
}

final class SerifTextView:NSTextView, NSPopoverDelegate {
    var root:URL!
    var report:(String)->Void = {_ in}
    var saveBody:((NSAttributedString)->Void)?
    weak var session:IdeaSession?
    private let dragSource=NoteDrag()
    private var insertion:NSRect?
    private var active:InlineItem?
    private var player:AVAudioPlayer?
    private var overlay:NSPopover?
    private var targetIndex=0
    private static let internalType=NSPasteboard.PasteboardType("com.wes.notebook.fragment")
    private static var fragment:(String,NSAttributedString)?

    override func didChangeText() {
        super.didChangeText()
        if let textStorage {
            textStorage.enumerateAttribute(.attachment,in:NSRange(location:0,length:textStorage.length)) { value,r,_ in
                guard let item=value as? InlineItem,item.item.kind == .idea,
                      let font=textStorage.attribute(.font,at:r.location,effectiveRange:nil) as? NSFont else {return}
                item.resize(font)
            }
            saveBody?(textStorage)
            if let active, position(of:active)==nil {stopPlayback()}
        }
    }
    private func position(of item:InlineItem)->Int? {
        guard let storage=textStorage else {return nil}
        var result:Int?
        storage.enumerateAttribute(.attachment,in:NSRange(location:0,length:storage.length)) { a,r,stop in
            if a as? InlineItem === item {result=r.location;stop.pointee=true}
        }
        return result
    }
    func item(at index:Int)->InlineItem? {
        guard let s=textStorage,index>=0,index<s.length else {return nil}
        return s.attribute(.attachment,at:index,effectiveRange:nil) as? InlineItem
    }
    func destination(_ name:String)throws ->URL {
        let dir=root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        return dir.appendingPathComponent(name)
    }
    func importURL(_ original:URL,from old:NoteMedia?=nil)throws -> NoteMedia {
        let scoped=original.startAccessingSecurityScopedResource()
        defer {if scoped {original.stopAccessingSecurityScopedResource()}}
        guard original.isFileURL else {throw IdeaError("Choose a file from this Mac.")}
        let url=original.resolvingSymlinksInPath()
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.contentTypeKey])
        guard info.isRegularFile == true else {throw IdeaError("Choose a file, or compress the folder first.")}
        let dest=try destination(url.lastPathComponent)
        try FileManager.default.copyItem(at:url,to:dest)
        let image=info.contentType?.conforms(to:.image)==true
        return NoteMedia(url:dest,kind:old?.kind ?? (image ? .image : .file),title:old?.title ?? url.lastPathComponent,duration:old?.duration ?? 0,peaks:old?.peaks ?? [])
    }
    func chooseFiles() {
        let panel=NSOpenPanel()
        panel.allowsMultipleSelection=true
        let range=selectedRange()
        if panel.runModal() == .OK { importFiles(panel.urls,range) }
    }
    private func importFiles(_ urls:[URL],_ range:NSRange) {
        var items=[NoteMedia]()
        for url in urls {
            do { items.append(try importURL(url)) } catch {report(error.localizedDescription)}
        }
        insert(items:items,at:range)
    }
    func insert(items:[NoteMedia],at range:NSRange) {
        guard !items.isEmpty else {return}
        let text=NSMutableAttributedString()
        let old = range.length > 0 ? textStorage?.attribute(.font,at:range.location,effectiveRange:nil) as? NSFont : nil
        let font=old ?? typingAttributes[.font] as? NSFont ?? TypeTools.serif(18)
        for item in items {text.append(InlineItem(item,root:root).sized(font))}
        replace(range,text)
    }
    private func replace(_ r:NSRange,_ text:NSAttributedString,caret:Int?=nil) {
        guard isEditable,r.location>=0,r.location<=string.utf16.count,NSMaxRange(r)<=string.utf16.count else {return}
        var style=typingAttributes
        style.removeValue(forKey:.attachment)
        style[.font] = style[.font] ?? TypeTools.serif(18)
        style[.foregroundColor] = style[.foregroundColor] ?? NSColor.white
        window?.makeFirstResponder(self)
        insertText(text,replacementRange:r)
        setSelectedRange(NSRange(location:min(string.utf16.count,caret ?? r.location+text.length),length:0))
        typingAttributes=style
        scrollRangeToVisible(selectedRange())
    }
    func move(from source:Int,to destination:Int) {
        guard item(at:source) != nil,let s=textStorage,destination>=0,destination<=s.length,
              destination != source,destination != source+1 else { return }
        let from=min(source,destination), to=max(source+1,destination)
        let range=NSRange(location:from,length:to-from)
        let block=NSMutableAttributedString(attributedString:s.attributedSubstring(from:range))
        let piece=s.attributedSubstring(from:NSRange(location:source,length:1))
        block.deleteCharacters(in:NSRange(location:source-from,length:1))
        let index=destination>source ? block.length : 0
        block.insert(piece,at:index)
        replace(range,block,caret:from+index+1)
    }
    override func copy(_ sender:Any?) {
        let r=selectedRange()
        guard r.length>0,let s=textStorage else {return}
        let text=s.attributedSubstring(from:r)
        guard text.string.contains("\u{fffc}") else {super.copy(sender);return}
        let token=UUID().uuidString, pb=NSPasteboard.general
        Self.fragment=(token,text)
        pb.clearContents()
        if r.length==1,let a=item(at:r.location) {
            pb.setString(a.url.absoluteString,forType:.fileURL)
            if a.item.kind == .image,let tiff=NSImage(contentsOf:a.url)?.tiffRepresentation {pb.setData(tiff,forType:.tiff)}
        }
        pb.setString(token,forType:Self.internalType)
        pb.setString(text.string,forType:.string)
    }
    override func cut(_ sender:Any?) {
        guard isEditable,selectedRange().length>0 else {return}
        copy(sender);replace(selectedRange(),NSAttributedString(string:""))
    }
    override func paste(_ sender:Any?) {
        guard isEditable else { return }
        if !accept(.general,at:selectedRange()) {pasteAsPlainText(sender)}
    }
    override func validateUserInterfaceItem(_ item:NSValidatedUserInterfaceItem)->Bool {
        if item.action == #selector(paste(_:)), canAccept(.general) {return isEditable}
        return super.validateUserInterfaceItem(item)
    }
    private func canAccept(_ board:NSPasteboard)->Bool {
        board.availableType(from:[Self.internalType,.fileURL,.png,.tiff]) != nil
    }
    @discardableResult func accept(_ board:NSPasteboard,at range:NSRange)->Bool {
        guard isEditable else {return false}
        do {
            if let (token,text)=Self.fragment,board.string(forType:Self.internalType)==token {
                let clone=NSMutableAttributedString(attributedString:text)
                for i in 0..<text.length {
                    guard let attachment=text.attribute(.attachment,at:i,effectiveRange:nil) as? InlineItem else {continue}
                    let item=try importURL(attachment.url,from:attachment.item)
                    let font=text.attribute(.font,at:i,effectiveRange:nil) as? NSFont ?? TypeTools.serif(18)
                    clone.replaceCharacters(in:NSRange(location:i,length:1),with:InlineItem(item,root:root).sized(font))
                }
                replace(range,clone);return true
            }
            if let files=board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],!files.isEmpty {
                importFiles(files,range);return true
            }
            if let bytes=board.data(forType:.png) ?? board.data(forType:.tiff) {
                guard let bitmap=NSBitmapImageRep(data:bytes),let png=bitmap.representation(using:.png,properties:[:]) else {throw IdeaError("Couldn’t read the clipboard image.")}
                let url=try destination("Screenshot.png")
                try png.write(to:url,options:.atomic)
                insert(items:[NoteMedia(url:url,kind:.image,title:"Screenshot")],at:range)
                return true
            }
        } catch {report(error.localizedDescription);return true}
        return false
    }
    private func hit(_ event:NSEvent)->(Int,InlineItem,NSRect)? {
        guard let manager=layoutManager,let box=textContainer,manager.numberOfGlyphs>0 else {return nil}
        let point=convert(event.locationInWindow,from:nil), origin=textContainerOrigin
        let glyph=manager.glyphIndex(for:NSPoint(x:point.x-origin.x,y:point.y-origin.y),in:box)
        guard glyph<manager.numberOfGlyphs else {return nil}
        let i=manager.characterIndexForGlyph(at:glyph)
        guard let media=item(at:i) else {return nil}
        let rect=manager.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:box).offsetBy(dx:origin.x,dy:origin.y)
        return rect.contains(point) ? (i,media,rect) : nil
    }
    override func mouseDown(with event:NSEvent) {
        guard isEditable,let (i,a,rect)=hit(event) else { super.mouseDown(with:event);return }
        window?.makeFirstResponder(self)
        let down=event.locationInWindow
        while let e=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]) {
            if e.type == .leftMouseUp {
                setSelectedRange(NSRange(location:i+1,length:0))
                if a.item.kind == .idea {
                    showPlayer(a,rect)
                } else if event.clickCount>1 {open(a)}
                else {setSelectedRange(NSRange(location:i,length:1))}
                return
            }
            if hypot(e.locationInWindow.x-down.x,e.locationInWindow.y-down.y)<4 {continue}
            dragSource.view=self;dragSource.index=i
            let drag=NSDraggingItem(pasteboardWriter:a.url as NSURL)
            drag.setDraggingFrame(rect,contents:(a.attachmentCell as? NSCell)?.image)
            beginDraggingSession(with:[drag],event:e,source:dragSource)
            return
        }
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        if sender.draggingSource is NoteDrag || canAccept(sender.draggingPasteboard) {return updateDrop(sender)}
        return super.draggingEntered(sender)
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation {
        if sender.draggingSource is NoteDrag || canAccept(sender.draggingPasteboard) {return updateDrop(sender)}
        return super.draggingUpdated(sender)
    }
    private func updateDrop(_ sender:NSDraggingInfo)->NSDragOperation {
        guard isEditable else {return []}
        if let e=NSApp.currentEvent {autoscroll(with:e)}
        let p=convert(sender.draggingLocation,from:nil)
        let i=characterIndexForInsertion(at:p)
        if let window {
            let screen=firstRect(forCharacterRange:NSRange(location:i,length:0),actualRange:nil)
            let line=convert(window.convertFromScreen(screen),from:nil)
            insertion=NSRect(x:line.minX,y:line.minY,width:2,height:max(18,line.height));needsDisplay=true
        }
        return (sender.draggingSource as? NoteDrag)?.view === self ? .move : .copy
    }
    override func draw(_ dirtyRect:NSRect) {
        super.draw(dirtyRect)
        if let insertion {NSColor.systemYellow.setFill();insertion.fill()}
    }
    override func draggingExited(_ sender:NSDraggingInfo?) {
        insertion=nil;needsDisplay=true;super.draggingExited(sender)
    }
    override func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool {
        if sender.draggingSource is NoteDrag || canAccept(sender.draggingPasteboard) {return isEditable}
        return super.prepareForDragOperation(sender)
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        insertion=nil;needsDisplay=true
        let p=convert(sender.draggingLocation,from:nil)
        let i=characterIndexForInsertion(at:p)
        if let source=sender.draggingSource as? NoteDrag,let view=source.view {
            if view === self { move(from:source.index,to:i) }
            else if let other=view.item(at:source.index) {
                do {insert(items:[try importURL(other.url,from:other.item)],at:NSRange(location:i,length:0))}
                catch {report(error.localizedDescription);return false}
            }
            return true
        }
        if accept(sender.draggingPasteboard,at:NSRange(location:i,length:0)) {return true}
        return super.performDragOperation(sender)
    }

    override func menu(for event:NSEvent)->NSMenu? {
        guard let (index,item,_)=hit(event),isEditable else {return super.menu(for:event)}
        targetIndex=index
        let menu=NSMenu()
        func add(_ label:String,_ action:Selector){menu.addItem(withTitle:label,action:action,keyEquivalent:"").target=self}
        add(item.item.kind == .idea ? "Open player" : "Open",#selector(activateItem))
        add("Rename…",#selector(renameItem))
        add("Save a copy…",#selector(exportItem))
        add("Show in Finder",#selector(revealItem))
        menu.addItem(.separator())
        add("Remove from note",#selector(removeItem))
        return menu
    }
    @objc private func activateItem() {if let a=item(at:targetIndex){open(a)}}
    private func open(_ a:InlineItem) {
        if a.item.kind == .idea {
            guard let i=position(of:a),let manager=layoutManager,let box=textContainer else {return}
            let glyph=manager.glyphIndexForCharacter(at:i)
            let rect=manager.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:box)
            showPlayer(a,rect.offsetBy(dx:textContainerOrigin.x,dy:textContainerOrigin.y))
            return
        }
        if !NSWorkspace.shared.open(a.url) { report("Couldn’t open this file.") }
    }
    @objc private func revealItem() {if let a=item(at:targetIndex){NSWorkspace.shared.activateFileViewerSelecting([a.url])}}
    @objc private func exportItem() {
        guard let a=item(at:targetIndex) else {return}
        let panel=NSSavePanel()
        panel.nameFieldStringValue = a.item.kind == .idea ? a.item.title.replacingOccurrences(of:"/",with:"-")+".wav" : a.item.filename
        if panel.runModal() == .OK,let url=panel.url {
            do {try Data(contentsOf:a.url,options:.mappedIfSafe).write(to:url,options:.atomic)}
            catch {report(error.localizedDescription)}
        }
    }
    @objc private func removeItem() {
        guard item(at:targetIndex) != nil else {return}
        replace(NSRange(location:targetIndex,length:1),NSAttributedString(string:""))
    }
    @objc private func renameItem() {
        guard let a=item(at:targetIndex) else {return}
        let dialog=NSAlert();dialog.messageText="Rename "+(a.item.kind == .idea ? "idea" : "attachment")
        let name=NSTextField(string:a.item.title);name.frame.size=NSSize(width:290,height:24)
        dialog.accessoryView=name;dialog.addButton(withTitle:"Save");dialog.addButton(withTitle:"Cancel")
        dialog.window.initialFirstResponder=name
        if dialog.runModal() == .alertFirstButtonReturn {rename(at:targetIndex,to:name.stringValue)}
    }
    func rename(at index:Int,to name:String) {
        let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty,var media=item(at:index)?.item else {return}
        media.title=name
        insert(items:[media],at:NSRange(location:index,length:1))
    }
    private func showPlayer(_ item:InlineItem,_ rect:NSRect) {
        stopPlayback()
        do {
            let audio=try AVAudioPlayer(contentsOf:item.url)
            let popup=NSPopover()
            popup.behavior = .transient
            popup.animates=false
            popup.delegate=self
            popup.appearance=NSAppearance(named:.darkAqua)
            let controls=IdeaControls(title:item.item.title,audio:audio,close:{ [weak self] in self?.stopPlayback() })
            popup.contentViewController=NSHostingController(rootView:controls.onDisappear { [weak self,weak audio] in
                guard let self, let audio, self.player === audio else { return }
                self.releasePlayer()
            })
            active=item; player=audio; overlay=popup
            popup.show(relativeTo:rect,of:self,preferredEdge:.maxY)
            guard popup.isShown, audio.play() else { throw IdeaError("Couldn’t play this idea. Check your sound output.") }
        } catch { stopPlayback(); report(error.localizedDescription) }
    }
    func popoverWillClose(_ notification:Notification) {
        guard let popup=notification.object as? NSPopover, popup === overlay else {return}
        releasePlayer()
    }
    private func releasePlayer() {
        player?.stop()
        player=nil; active=nil; overlay=nil
    }
    func stopPlayback() {
        let popup=overlay
        popup?.delegate=nil
        releasePlayer()
        popup?.close()
    }
}

struct IdeaControls:View {
    let title:String
    let audio:AVAudioPlayer
    let close:()->Void
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Text(title).font(.system(size:16,weight:.medium,design:.serif)).lineLimit(1)
                Spacer()
                Button(action:close) { Image(systemName:"xmark") }.help("Close player")
            }
            TimelineView(.periodic(from:.now,by:0.08)) { _ in
                HStack(spacing:9) {
                    Button {
                        if audio.isPlaying { audio.pause() }
                        else {
                            if audio.currentTime >= audio.duration { audio.currentTime=0 }
                            audio.play()
                        }
                    } label: {
                        Image(systemName:audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size:26)).foregroundStyle(Palette.gold)
                    }.accessibilityLabel(audio.isPlaying ? "Pause" : "Play")
                    Text(ideaTime(audio.currentTime))
                    Slider(value:Binding(get:{audio.currentTime},set:{audio.currentTime=$0}),
                           in:0...max(0.001,audio.duration)).accessibilityLabel("Playback position")
                    Text(ideaTime(audio.duration))
                }.font(.system(size:11,design:.monospaced))
            }
        }.padding(14).frame(width:302).buttonStyle(.plain).tint(Palette.gold)
         .background(Palette.bg).foregroundStyle(Palette.ink)
    }
}
