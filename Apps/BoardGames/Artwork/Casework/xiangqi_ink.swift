// Run on macOS with the Kaiti font collection installed. Only the rendered
// alpha mask ships. Home and both board modes read the same stamp artwork.
import AppKit
import CoreText

let name = "STKaitiTC-Bold"
let size: CGFloat = 512
let font: CTFont = {
    if let file = CommandLine.arguments.dropFirst().first {
        let url = URL(fileURLWithPath: file) as CFURL
        let faces = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor] ?? []
        for face in faces {
            let candidate = CTFontCreateWithFontDescriptor(face, size, nil)
            if CTFontCopyPostScriptName(candidate) as String == name { return candidate }
        }
    }
    let installed = CTFontCreateWithName(name as CFString, size, nil)
    precondition(CTFontCopyPostScriptName(installed) as String == name, "Pass the path to Kaiti.ttc")
    return installed
}()

let context = CGContext(data: nil, width: 2048, height: 2048, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.setFillColor(gray: 1, alpha: 1)
context.setStrokeColor(gray: 1, alpha: 1)
context.setLineJoin(.round)

func letter(_ text: Character, x: CGFloat, height: CGFloat, weight: CGFloat) {
    var code = text.utf16.first!
    var glyph = CGGlyph()
    precondition(CTFontGetGlyphsForCharacters(font, &code, &glyph, 1) && glyph != 0)
    let path = CTFontCreatePathForGlyph(font, glyph, nil)!
    let bounds = path.boundingBoxOfPath
    let scale = height / max(bounds.width, bounds.height)
    context.saveGState()
    context.translateBy(x: x, y: 0)
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: -bounds.midX, y: -bounds.midY)
    context.addPath(path)
    context.setLineWidth(weight)
    context.drawPath(using: weight == 0 ? .fill : .fillStroke)
    context.restoreGState()
}

for (i, label) in ["帥", "仕", "相", "傌", "俥", "炮", "兵", "將", "士", "象", "馬", "車", "砲", "卒", "楚河", "漢界"].enumerated() {
    context.saveGState()
    context.translateBy(x: (CGFloat(i % 4) + 0.5) * size, y: (3.5 - CGFloat(i / 4)) * size)
    if label.count == 1 {
        let scale: CGFloat = label == "士" || label == "仕" ? 0.94 : 1
        letter(label.first!, x: 0, height: size * 0.565 * scale, weight: 5.6)
        for (radius, width, alpha) in [(0.411, 0.016, 1.0), (0.436, 0.006, 0.55)] {
            context.setAlpha(alpha)
            context.setLineWidth(width * size)
            let r = radius * size
            context.strokeEllipse(in: CGRect(x: -r, y: -r, width: 2*r, height: 2*r))
        }
    } else {
        for (offset, character) in label.enumerated() {
            letter(character, x: (CGFloat(offset) - 0.5) * size / 2, height: size * 0.201, weight: 0)
        }
    }
    context.restoreGState()
}
let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: "XiangqiInk.png"))
