import AppKit
import SwiftUI
import AVFoundation

// Run with Tools/CheckNotes.sh. Uses a scratch folder, synthetic mono samples
// and a private pasteboard, leaving the user's notebook and clipboard alone.
@main @MainActor struct CheckNotes {
    static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance=NSAppearance(named:.darkAqua)
        app.finishLaunching()
        let dir=URL(fileURLWithPath:CommandLine.arguments[1])
        let scratch=dir.appendingPathComponent(UUID().uuidString)
        let selected=InputDevice(id:2,uid:"interface",name:"USB",channels:2)
        let recycled=InputDevice(id:2,uid:"other",name:"USB",channels:2)
        let same=InputDevice(id:7,uid:"interface",name:"USB",channels:2)
        precondition(selected.replacement(in:[recycled],channel:1) == nil)
        precondition(selected.replacement(in:[recycled,same],channel:1) == same)
        precondition(selected.replacement(in:[same],channel:2) == nil)
        print("Reconnect matches device UID and checks channel availability")
        let input=GuitarInput()
        let store=Notebook(root:scratch.appendingPathComponent("Notes"))
        store.add("Rehearsal")
        store.edit(store.selected!) { $0.title="Set list"; $0.tags="ensemble" }
        store.add("Guitar")
        let id=store.selected!
        let text=NSMutableAttributedString(string:"Two ways to play the bridge\n\n🎸 Try this   before the turnaround.\n\nListen back for the accents.\n\n",
            attributes:[.font:TypeTools.serif(19),.foregroundColor:NSColor.white])
        text.addAttribute(.font,value:NSFont(name:"TimesNewRomanPS-BoldMT",size:25)!,range:NSRange(location:0,length:27))
        text.addAttribute(.underlineStyle,value:1,range:(text.string as NSString).range(of:"accents"))
        store.edit(id) {
            $0.title="Bridge ideas"; $0.tags="swing, rhythm"
            $0.body=text.rtf(from:NSRange(location:0,length:text.length),documentAttributes:[:])!
            $0.plain=text.string
        }
        let size=NSSize(width:970,height:875)
        let window=NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        func show(_ notebook:Notebook)->SerifTextView {
            let page=NotesPage(store:notebook,input:input,setup:.constant(false)).frame(width:size.width,height:size.height).background(Palette.bg).foregroundStyle(Palette.ink).tint(Palette.gold).environment(\.colorScheme,.dark)
            let root=NSHostingView(rootView:page)
            window.contentView=root
            window.setContentSize(size)
            window.display()
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.35))
            func find(_ v:NSView)->SerifTextView? {
                if let t=v as? SerifTextView {return t}
                for sub in v.subviews { if let t=find(sub) {return t} }
                return nil
            }
            let view=find(root)!
            window.makeFirstResponder(view)
            return view
        }
        let v=show(store)
        precondition(v.string==text.string)
        let at=(v.string as NSString).range(of:"   ").location+1
        v.setSelectedRange(NSRange(location:at,length:0))
        let session=v.session!
        let rate=48000.0, count=192000
        let original=(0..<count).map { i -> Float in
            let wave = sin(Double(i)*2*Double.pi*196/rate)
            return Float(0.43*wave*exp(-Double(i%24000)/13500.0))
        }
        session.name="New idea"
        session.writeTake(v,input:input,rate:rate)
        precondition(!v.isEditable && session.recording)
        let url=session.url!
        original.withUnsafeBufferPointer { buf in
            for start in stride(from:0,to:count,by:511) {
                input.ideaSink.receive(buf.baseAddress!+start,min(511,count-start))
                if start%16==0 {Thread.sleep(forTimeInterval:0.003)}
            }
        }
        session.stop()
        precondition(!session.recording && v.isEditable && store.error.isEmpty)
        precondition(v.item(at:at)?.item.duration==4)
        let read=try AVAudioFile(forReading:url)
        precondition(read.length==Int64(count) && read.processingFormat.channelCount==1 && read.processingFormat.sampleRate==rate)
        let out=AVAudioPCMBuffer(pcmFormat:read.processingFormat,frameCapacity:UInt32(count))!
        try read.read(into:out)
        for i in 0..<count {precondition(abs(out.floatChannelData![0][i]-original[i]) < 0.000001)}
        print("WAV round trip passed");fflush(stdout)
        precondition(v.item(at:at)?.item.kind == .idea,"Audio missing")
        precondition(store.entries.first?.media?.count==1,"Entry not updated")
        v.rename(at:at,to:"Soft thumb take")
        precondition(v.item(at:at)?.item.title == "Soft thumb take")
        let board=NSPasteboard.withUniqueName()
        defer {board.releaseGlobally()}
        let sheet=scratch.appendingPathComponent("Bridge variations.txt")
        try "Play two bars, rest for two.".write(to:sheet,atomically:true,encoding:.utf8)
        board.writeObjects([sheet as NSURL])
        precondition(v.accept(board,at:NSRange(location:v.string.utf16.count,length:0)))
        let imageURL=URL(fileURLWithPath:CommandLine.arguments[2])
        let picture=try Data(contentsOf:imageURL)
        board.clearContents()
        board.setData(picture,forType:.png)
        v.insertText("\n\n",replacementRange:NSRange(location:v.string.utf16.count,length:0))
        precondition(v.accept(board,at:NSRange(location:v.string.utf16.count,length:0)))
        precondition(store.entries.first!.media!.count==3)
        let before=v.string
        v.move(from:at,to:v.string.utf16.count)
        precondition(v.item(at:v.string.utf16.count-1)?.item.kind == .idea)
        v.move(from:v.string.utf16.count-1,to:at)
        precondition(v.string==before)
        try FileManager.default.removeItem(at:sheet)
        let saved=Notebook(root:store.root)
        let again=show(saved)
        precondition(again.string==before && again.item(at:at)?.item.title=="Soft thumb take","Restoration failed")
        let media=saved.entries.first!.media!
        for file in media {precondition(FileManager.default.fileExists(atPath:file.url(in:again.root).path))}
        let a=again.item(at:at)!
        let dot=(a.attachmentCell as! NSCell).image!.size
        precondition(dot.width==dot.height && dot.width<=19 && dot.width>=8)
        let big=InlineItem(a.item,root:saved.assets(id))
        let formatted=big.sized(TypeTools.serif(28))
        var roundtrip=NotebookEntry()
        try NoteDocument.save(formatted,into:&roundtrip)
        let loaded=try NoteDocument.load(roundtrip,root:saved.assets(id))
        let restored=loaded.attribute(.attachment,at:0,effectiveRange:nil) as! InlineItem
        precondition((restored.attachmentCell as! NSCell).image!.size.width==25)
        print("Compact inline recording and heading size round trip passed")
        let player=try AVAudioPlayer(contentsOf:a.url)
        precondition(abs(player.duration-4)<0.01)
        let attr=again.textStorage!
        precondition(attr.attribute(.underlineStyle,at:(again.string as NSString).range(of:"accents").location,effectiveRange:nil) as? Int == 1)
        precondition((attr.attribute(.font,at:1,effectiveRange:nil) as! NSFont).pointSize == 25)
        print("Clipboard, file copy, move, rename, Unicode text and playback source passed")
        let lm=again.layoutManager!
        for i in media {
            let glyph=lm.glyphIndexForCharacter(at:i.index)
            let rect=lm.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:again.textContainer!)
            let point=again.convert(NSPoint(x:rect.midX+again.textContainerOrigin.x,y:rect.midY+again.textContainerOrigin.y),to:nil)
            let event=NSEvent.mouseEvent(with:.rightMouseDown,location:point,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            let menu=again.menu(for:event)!
            menu.update()
            precondition(menu.item(withTitle:"Rename…")?.isEnabled == true,"Cannot rename \(i.title)")
        }
        print("Hit testing and context menus passed")
        let unused=saved.assets(id).appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:unused,withIntermediateDirectories:true)
        try Data([1,2,3]).write(to:unused.appendingPathComponent("unused.bin"))
        let usage=saved.storage()
        precondition(usage.folders.contains(unused) && usage.linked > 0)
        precondition(Set(media.map(\.folder)).isDisjoint(with:usage.folders.compactMap{UUID(uuidString:$0.lastPathComponent)}))
        let savedNote=try Data(contentsOf:saved.file(id))
        try Data([0]).write(to:saved.file(id),options:.atomic)
        precondition(!saved.storage().folders.contains(unused))
        try savedNote.write(to:saved.file(id),options:.atomic)
        print("Storage protects linked attachments and unreadable notes")
        let root=window.contentView!
        root.layoutSubtreeIfNeeded()
        let bitmap=root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("Notes.png"))
        window.close()
        exit(0)
    }
}
