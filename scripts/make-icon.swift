// Draws the App Store icon (1024 px, opaque, full bleed: iOS rounds the corners itself) from the brand mark of llcformation.cc:
// the L and its quarter circle, in white on the brand teal, on the mark's own 64-unit grid.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let k: CGFloat = 1.16 // a little larger than in the favicon, centred, so it reads well at home-screen size
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(srgbRed: 0x0E / 255, green: 0x74 / 255, blue: 0x90 / 255, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
// The 64-unit grid, origin top-left, scaled about its centre.
ctx.translateBy(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
ctx.scaleBy(x: CGFloat(size) / 64 * k, y: -CGFloat(size) / 64 * k)
ctx.translateBy(x: -32, y: -32)

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let mark = CGMutablePath()
mark.move(to: p(14, 30))
mark.addArc(tangent1End: p(14, 14), tangent2End: p(20, 14), radius: 4)
mark.addArc(tangent1End: p(26, 14), tangent2End: p(26, 20), radius: 4)
mark.addLine(to: p(26, 38))
mark.addArc(tangent1End: p(50, 38), tangent2End: p(50, 44), radius: 4)
mark.addArc(tangent1End: p(50, 50), tangent2End: p(44, 50), radius: 4)
mark.addArc(tangent1End: p(14, 50), tangent2End: p(14, 40), radius: 8)
mark.closeSubpath()
mark.move(to: p(30, 30))
mark.addArc(tangent1End: p(30, 14), tangent2End: p(32, 14), radius: 2)
mark.addLine(to: p(32, 14))
mark.addCurve(to: p(50, 32), control1: p(41.94, 14), control2: p(50, 22.06))
mark.addArc(tangent1End: p(50, 34), tangent2End: p(46, 34), radius: 2)
mark.addArc(tangent1End: p(30, 34), tangent2End: p(30, 30), radius: 2)
mark.closeSubpath()
ctx.addPath(mark)
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.fillPath()

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest), "could not write \(out.path)")
print("wrote \(out.path)")
