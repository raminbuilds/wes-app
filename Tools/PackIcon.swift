import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Compile the supplied square PNG as a macOS icon, preserving the artwork.
// Only the exterior white matte is excluded from the icon's alpha channel.
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let out = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let cg = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(source as CFURL,nil)!,0,nil)!
let w = cg.width, h = cg.height
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func bitmap(_ size: Int) -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size*4,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
let original = bitmap(w)
original.draw(cg, in: CGRect(x:0,y:0,width:w,height:h))
let rgba = original.data!.assumingMemoryBound(to: UInt8.self)
for i in stride(from:0,to:w*h*4,by:4) where abs(Int(rgba[i])-Int(rgba[i+2])) < 4 {
    let coverage = min(1, max(0, Double(255-Int(rgba[i]))/245))
    for c in 0...2 { rgba[i+c] = UInt8((10*coverage).rounded()) }
    rgba[i+3] = UInt8((255*coverage).rounded())
}
let logo = original.makeImage()!
for points in [16,32,128,256,512] {
    for scale in 1...2 {
        let file = out.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png")
        let px = points*scale, context = bitmap(px)
        context.interpolationQuality = .high
        let inset = Double(px)*0.09375
        context.draw(logo, in:CGRect(x:0,y:0,width:px,height:px).insetBy(dx:inset,dy:inset))
        let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest,context.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
