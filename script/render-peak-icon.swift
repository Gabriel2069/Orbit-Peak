// Crivo 06: render approved Peak artwork into the existing app icon asset catalog.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: "Sapphire/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let gradient = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 168.0/255, green: 209.0/255, blue: 1, alpha: 1),
    CGColor(srgbRed: 61.0/255, green: 99.0/255, blue: 166.0/255, alpha: 1)
] as CFArray, locations: [0, 1])!
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let tower = CGMutablePath()
tower.move(to: p(25,53)); tower.addLine(to: p(25,34)); tower.addLine(to: p(56,9)); tower.addLine(to: p(87,34))
tower.move(to: p(87,82)); tower.addLine(to: p(87,94)); tower.addLine(to: p(56,116)); tower.addLine(to: p(25,94))
tower.move(to: p(25,34)); tower.addLine(to: p(56,51)); tower.addLine(to: p(87,34))
tower.move(to: p(56,91)); tower.addLine(to: p(56,116))
let orbit = CGMutablePath()
orbit.move(to: p(9,58))
orbit.addCurve(to: p(29,77), control1: p(0,72), control2: p(11,81))
orbit.addCurve(to: p(101,49), control1: p(55,71), control2: p(82,64))
orbit.addQuadCurve(to: p(104,38), control: p(106,44))
var local = CGAffineTransform(scaleX: 100.0/132, y: 100.0/132).translatedBy(x: 10, y: 3)
let outline = CGMutablePath()
outline.addPath(tower.copy(strokingWithWidth: 15.84, lineCap: .round, lineJoin: .round, miterLimit: 10), transform: local)
outline.addPath(orbit.copy(strokingWithWidth: 10.56, lineCap: .round, lineJoin: .round, miterLimit: 10), transform: local)
for pixels in [16,32,64,128,256,512,1024] {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: CGFloat(pixels)/100, y: -CGFloat(pixels)/100)
    ctx.translateBy(x: 12, y: 12); ctx.scaleBy(x: 0.76, y: 0.76)
    // Clip each stroked shape separately to preserve the union at any overlap.
    for (path, width) in [(tower, CGFloat(15.84)),(orbit, CGFloat(10.56))] {
        ctx.saveGState()
        let stroked = path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
        guard let transformed = stroked.copy(using: &local) else { fatalError("Peak icon transform failed") }
        ctx.addPath(transformed)
        ctx.clip()
        ctx.drawLinearGradient(gradient, start: .zero, end: p(100,100), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
        ctx.restoreGState()
    }
    let dest = CGImageDestinationCreateWithURL(out.appendingPathComponent("Peak-\(pixels).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Peak icon export failed") }
}
