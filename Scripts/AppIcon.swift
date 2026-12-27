import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// The app mark is drawn at each icon size to keep the small versions crisp.
func icon(_ pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
               cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
    let background = box(100, 100, 824, 824, radius: 193)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -CGFloat(pixels) * 0.018),
                blur: CGFloat(pixels) * 0.035, color: CGColor(gray: 0, alpha: 0.26))
    c.addPath(background)
    c.fillPath()
    c.restoreGState()
    c.addPath(background)
    c.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [
        CGColor(red: 0.13, green: 0.82, blue: 0.78, alpha: 1),
        CGColor(red: 0, green: 0.54, blue: 0.66, alpha: 1),
        CGColor(red: 0.035, green: 0.26, blue: 0.54, alpha: 1)
    ] as CFArray, locations: [0, 0.56, 1])!
    c.drawLinearGradient(gradient, start: CGPoint(x: 245, y: 935),
                         end: CGPoint(x: 805, y: 90), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.addPath(background)
    c.setStrokeColor(CGColor(gray: 1, alpha: 0.32))
    c.setLineWidth(12)
    c.strokePath()
    c.setStrokeColor(CGColor(gray: 1, alpha: 0.95))
    c.setLineWidth(pixels < 48 ? 64 : 52)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.move(to: CGPoint(x: 380, y: 340))
    c.addLine(to: CGPoint(x: 298, y: 340))
    c.addArc(tangent1End: CGPoint(x: 230, y: 340), tangent2End: CGPoint(x: 230, y: 408), radius: 68)
    c.addLine(to: CGPoint(x: 230, y: 658))
    c.addArc(tangent1End: CGPoint(x: 230, y: 726), tangent2End: CGPoint(x: 298, y: 726), radius: 68)
    c.addLine(to: CGPoint(x: 701, y: 726))
    c.addArc(tangent1End: CGPoint(x: 769, y: 726), tangent2End: CGPoint(x: 769, y: 658), radius: 68)
    c.addLine(to: CGPoint(x: 769, y: 594))
    c.strokePath()
    if pixels >= 48 {
        c.setLineWidth(38)
        c.move(to: CGPoint(x: 461, y: 496))
        c.addLine(to: CGPoint(x: 351, y: 606))
        c.move(to: CGPoint(x: 351, y: 525))
        c.addLine(to: CGPoint(x: 351, y: 606))
        c.addLine(to: CGPoint(x: 432, y: 606))
        c.strokePath()
    }
    c.addPath(box(477, 262, 346, 252, radius: 54))
    c.setFillColor(CGColor(gray: 1, alpha: 1))
    c.fillPath()
    c.move(to: CGPoint(x: 615, y: 323))
    c.addLine(to: CGPoint(x: 615, y: 453))
    c.addLine(to: CGPoint(x: 719, y: 388))
    c.closePath()
    c.setFillColor(CGColor(red: 0.02, green: 0.42, blue: 0.62, alpha: 1))
    c.fillPath()
    return c.makeImage()!
}

// Each ICNS entry contains a four-character type, a big-endian length
// including the header, and PNG data for that scale.
func chunk(_ type: String, _ payload: Data) -> Data {
    var result = Data(type.utf8)
    withUnsafeBytes(of: UInt32(payload.count + 8).bigEndian) { result.append(contentsOf: $0) }
    result.append(payload)
    return result
}

var entries = Data()
for (type, pixels) in [("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64),
                       ("ic07", 128), ("ic08", 256), ("ic13", 256), ("ic09", 512),
                       ("ic14", 512), ("ic10", 1024)] {
    let png = NSMutableData()
    let file = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, icon(pixels), nil)
    precondition(CGImageDestinationFinalize(file))
    entries.append(chunk(type, png as Data))
}
try chunk("icns", entries).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
