// App Store screenshots with a headline: each raw simulator capture (1320 x 2868) set on the brand teal with a headline
// above it, the store's 6.9" size. Usage: frame-screenshots <raw dir> <out dir>
// Captions by file-name prefix, in the language of the folder (store/words); brand: white words on the brand teal.
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let english: [String: String] = [
    "01": "What a US LLC costs,\nstate by state",
    "02": "Every service, priced\nfor your company",
    "03": "The whole bill,\nline by line",
    "04": "All 50 states and DC,\nlowest first",
    "05": "Never miss\na filing deadline",
]
func captions(_ language: String) throws -> [String: String] {
    guard language != "en" else { return english }
    let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "store/words/\(language).json"))) as! [String: Any]
    let words = raw["strings"] as! [String: String]
    return ["01": words["state_charges"]!, "02": words["services_title"]!, "03": words["full_bill"]!, "04": words["every_state"]!, "05": words["never_miss"]!]
}
let W = 1320, H = 2868
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let paper = CGColor(srgbRed: 0x0E / 255, green: 0x74 / 255, blue: 0x90 / 255, alpha: 1)
let ink = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

func load(_ url: URL) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

let inDir = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
let captionOf = try captions(inDir.lastPathComponent)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let files = try FileManager.default.contentsOfDirectory(atPath: inDir.path).filter { $0.hasSuffix(".png") }.sorted()
for name in files {
    guard let caption = captionOf[String(name.prefix(2))], let shot = load(inDir.appendingPathComponent(name)) else { continue }
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(paper)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    // Headline: centred, two lines, in the system's bold face.
    let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, 104, inDir.lastPathComponent as CFString)!
    let para: CTParagraphStyle = {
        var align = CTTextAlignment.center
        var spacing: CGFloat = 1.05
        let settings = [
            CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: &align),
            CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: &spacing),
        ]
        return CTParagraphStyleCreate(settings, settings.count)
    }()
    let text = NSAttributedString(string: caption, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): para,
    ])
    let setter = CTFramesetterCreateWithAttributedString(text)
    // The narrowest box that keeps the same number of lines: the lines come out even, never one word alone on the last.
    func lines(_ width: CGFloat) -> Int {
        CFArrayGetCount(CTFrameGetLines(CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 2000), transform: nil), nil)))
    }
    let words = caption.components(separatedBy: CharacterSet(charactersIn: " \n")).map { word in
        CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: word, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])), nil, nil, nil)
    }
    let full = CGFloat(W) - 160, wanted = lines(full)
    var width = full
    while wanted > 1, width - 20 > CGFloat(words.max() ?? 0) + 8, lines(width - 20) == wanted { width -= 20 }
    let textBox = CGRect(x: (CGFloat(W) - width) / 2, y: CGFloat(H) - 540, width: width, height: 420)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: textBox, transform: nil), nil)
    CTFrameDraw(frame, ctx)

    // The app screen below, scaled, with rounded corners and a soft shadow.
    let scale: CGFloat = 0.80
    let sw = CGFloat(shot.width) * scale * CGFloat(W) / CGFloat(shot.width) / 1.0
    let sh = CGFloat(shot.height) * sw / CGFloat(shot.width)
    let rect = CGRect(x: (CGFloat(W) - sw) / 2, y: CGFloat(H) - 600 - sh, width: sw, height: sh)
    let radius: CGFloat = 80
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 60, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.clip()
    ctx.draw(shot, in: rect)
    ctx.restoreGState()

    let out = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
    print("framed \(name)")
}
