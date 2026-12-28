import AppKit
import ImageIO
import UniformTypeIdentifiers

struct NoteMedia:Codable,Equatable {
    enum Kind:String,Codable { case file,image,idea }
    var index = 0
    var folder:UUID
    var filename:String
    var kind:Kind
    var title:String
    var duration:Double
    var peaks:[Float]
    init(url:URL,kind:Kind,title:String,duration:Double=0,peaks:[Float]=[]) {
        folder=UUID(uuidString:url.deletingLastPathComponent().lastPathComponent)!
        filename=url.lastPathComponent; self.kind=kind; self.title=title
        self.duration=duration; self.peaks=peaks
    }
    func url(in root:URL)->URL {
        guard filename != ".",filename != "..", !filename.contains("/") else { return root.appendingPathComponent("unavailable") }
        return root.appendingPathComponent(folder.uuidString).appendingPathComponent(filename)
    }
}

final class InlineItem:NSTextAttachment {
    let item:NoteMedia
    let url:URL
    @MainActor init(_ media:NoteMedia,root:URL) {
        item=media; url=media.url(in:root)
        super.init(data:nil,ofType:nil)
        attachmentCell=NSTextAttachmentCell(imageCell:picture())
    }
    required init?(coder:NSCoder) {return nil}

    @MainActor func sized(_ font:NSFont) -> NSAttributedString {
        let text=NSMutableAttributedString(attachment:self)
        if item.kind == .idea {
            resize(font)
            text.addAttribute(.font,value:font,range:NSRange(location:0,length:1))
        }
        return text
    }
    @MainActor func resize(_ font:NSFont) {
        guard item.kind == .idea, let cell=attachmentCell as? NSCell else {return}
        let diameter=max(8,round(font.pointSize*0.9))
        if cell.image?.size.width != diameter { cell.image=picture(diameter:diameter) }
    }
    @MainActor func picture(diameter:CGFloat=18)->NSImage {
        let exists=FileManager.default.fileExists(atPath:url.path)
        if exists && item.kind == .image,let source=CGImageSourceCreateWithURL(url as CFURL,nil),
           let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:680] as CFDictionary) {
            let w=CGFloat(cg.width),h=CGFloat(cg.height)
            let k=min(1,320/w,216/h)
            return NSImage(cgImage:cg,size:NSSize(width:w*k,height:h*k))
        }
        let audio=item.kind == .idea
        let size=audio ? NSSize(width:diameter,height:diameter) : NSSize(width:216,height:34)
        let image=NSImage(size:size)
        image.lockFocus()
        defer {image.unlockFocus()}
        let gold=NSColor(srgbRed:212/255,green:166/255,blue:58/255,alpha:1)
        if audio {
            (exists ? gold : NSColor.gray).setFill()
            NSBezierPath(ovalIn:NSRect(origin:.zero,size:size).insetBy(dx:0.5,dy:0.5)).fill()
            NSColor.black.setFill()
            let path=NSBezierPath()
            path.move(to:NSPoint(x:diameter*0.39,y:diameter*0.27))
            path.line(to:NSPoint(x:diameter*0.73,y:diameter*0.50))
            path.line(to:NSPoint(x:diameter*0.39,y:diameter*0.73))
            path.close(); path.fill()
            return image
        }
        let box=NSBezierPath(roundedRect:NSRect(origin:.zero,size:size).insetBy(dx:1,dy:1),xRadius:9,yRadius:9)
        NSColor(white:0.12,alpha:1).setFill(); box.fill()
        gold.withAlphaComponent(0.4).setStroke();box.stroke()
        let style=NSMutableParagraphStyle();style.lineBreakMode = .byTruncatingMiddle
        func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ font:NSFont,_ color:NSColor) {
            (s as NSString).draw(in:NSRect(x:x,y:y,width:w,height:17),withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:style])
        }
        let name = exists ? item.title : "Missing · "+item.title
        NSWorkspace.shared.icon(forFile:url.path).draw(in:NSRect(x:8,y:6,width:22,height:22))
        label(name,35,8,171,.systemFont(ofSize:13,weight:.medium),gold)
        return image
    }
}

// The RTF is light enough to save on each edit. Each attachment occupies one
// UTF-16 position in both representations, including after emoji or accented text.
@MainActor enum NoteDocument {
    static func save(_ text:NSAttributedString,into entry:inout NotebookEntry) throws {
        let copy=NSMutableAttributedString(attributedString:text)
        let range=NSRange(location:0,length:text.length)
        var media=[NoteMedia]()
        text.enumerateAttribute(.attachment,in:range) { value,r,_ in
            guard let inline=value as? InlineItem else {return}
            for index in r.location..<NSMaxRange(r) {
                var item=inline.item; item.index=index; media.append(item)
                let font=text.attribute(.font,at:index,effectiveRange:nil) as? NSFont ?? TypeTools.serif(18)
                copy.replaceCharacters(in:NSRange(location:index,length:1),with:NSAttributedString(string:"◊",attributes:[.font:font]))
            }
        }
        guard let data=copy.rtf(from:range,documentAttributes:[:]) else {throw IdeaError("Couldn’t save this text.")}
        let searchable=NSMutableString(string:copy.string)
        for item in media.reversed() {searchable.replaceCharacters(in:NSRange(location:item.index,length:1),with:"["+item.title+"]")}
        entry.body=data; entry.media=media; entry.plain=searchable as String
    }
    static func load(_ entry:NotebookEntry,root:URL) throws -> NSAttributedString {
        if entry.body.isEmpty {return NSAttributedString(string:"")}
        guard let result=NSMutableAttributedString(rtf:entry.body,documentAttributes:nil) else {throw IdeaError("Couldn’t open the note’s formatted text.")}
        for item in entry.media ?? [] {
            let pos=item.index
            guard pos>=0,pos<result.length,(result.string as NSString).character(at:pos)==0x25ca else {
                throw IdeaError("Couldn’t restore the attachments. Your saved note is unchanged.")
            }
            let font=result.attribute(.font,at:pos,effectiveRange:nil) as? NSFont ?? TypeTools.serif(18)
            result.replaceCharacters(in:NSRange(location:pos,length:1),with:InlineItem(item,root:root).sized(font))
        }
        return result
    }
}
