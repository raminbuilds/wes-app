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

    @MainActor func picture(progress:Double=0,playing:Bool=false)->NSImage {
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
        let size=NSSize(width:audio ? 255 : 216,height:audio ? 53 : 34)
        let image=NSImage(size:size)
        image.lockFocus()
        defer {image.unlockFocus()}
        let gold=NSColor(srgbRed:212/255,green:166/255,blue:58/255,alpha:1)
        let box=NSBezierPath(roundedRect:NSRect(origin:.zero,size:size).insetBy(dx:1,dy:1),xRadius:9,yRadius:9)
        NSColor(white:0.12,alpha:1).setFill(); box.fill()
        gold.withAlphaComponent(0.4).setStroke();box.stroke()
        let style=NSMutableParagraphStyle();style.lineBreakMode = .byTruncatingMiddle
        func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ font:NSFont,_ color:NSColor) {
            (s as NSString).draw(in:NSRect(x:x,y:y,width:w,height:17),withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:style])
        }
        let name = exists ? item.title : "Missing · "+item.title
        if audio {
            gold.setFill(); NSBezierPath(ovalIn:NSRect(x:10,y:11,width:31,height:31)).fill()
            NSColor.black.setFill()
            if playing {
                for x in [21,27] {NSBezierPath(rect:NSRect(x:x,y:20,width:3,height:13)).fill()}
            } else {
                let path=NSBezierPath()
                path.move(to:NSPoint(x:22,y:19));path.line(to:NSPoint(x:33,y:26));path.line(to:NSPoint(x:22,y:33));path.close();path.fill()
            }
            label(name,49,28,144,.systemFont(ofSize:12,weight:.medium),.white)
            label(ideaTime(progress>0 ? item.duration*progress : item.duration),201,28,51,.monospacedDigitSystemFont(ofSize:11,weight:.medium),gold)
            let peak=max(item.peaks.max() ?? 0,0.0001)
            for i in 0..<49 {
                let a=i*item.peaks.count/49, b=min(item.peaks.count,max(a+1,(i+1)*item.peaks.count/49))
                let h=max(2,16*CGFloat((item.peaks[a..<b].max() ?? 0)/peak).squareRoot())
                gold.withAlphaComponent(Double(i)/49 < progress ? 1 : 0.52).setFill()
                NSBezierPath(roundedRect:NSRect(x:49+CGFloat(i)*4,y:17-h/2,width:2.4,height:h),xRadius:1,yRadius:1).fill()
            }
        } else {
            NSWorkspace.shared.icon(forFile:url.path).draw(in:NSRect(x:8,y:6,width:22,height:22))
            label(name,35,8,171,.systemFont(ofSize:13,weight:.medium),gold)
        }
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
                copy.replaceCharacters(in:NSRange(location:index,length:1),with:NSAttributedString(string:"◊",attributes:[.font:TypeTools.serif(18)]))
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
            result.replaceCharacters(in:NSRange(location:pos,length:1),with:NSAttributedString(attachment:InlineItem(item,root:root)))
        }
        return result
    }
}
