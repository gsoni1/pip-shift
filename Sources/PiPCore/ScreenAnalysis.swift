import CoreGraphics
import CoreVideo
import Foundation
import Vision

public enum ScreenAnalysis {
    /// The capture must exclude the player so we can evaluate what's underneath it.
    /// Returned rectangles use global display points with the origin at the top left.
    public static func analyze(_ image: CGImage, in display: CGRect) throws -> (text: [CGRect], obstacles: [CGRect]) {
        guard !display.isEmpty, !display.isInfinite else { throw AnalysisError.invalidDisplay }
        let tiles = try inspectEdges(image, in: display)

        // Ask only for bounding boxes. No transcription or language model is needed.
        let request = VNDetectTextRectanglesRequest()
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let text = (request.results ?? []).map { displayRect(for: $0.boundingBox, in: display) }
            return (text.isEmpty ? tiles.likelyText : text, tiles.obstacles)
        } catch {
            // Some machines cannot allocate Vision's processing buffers. Keep the
            // player away from tiles with multiple rows of letter-sized edges.
            return (tiles.likelyText, tiles.obstacles)
        }
    }

    // Use the full-resolution brightness plane directly. This avoids two
    // full-screen color conversions for the fingerprint and edge checks.
    public static func luminance(_ buffer: CVPixelBuffer) -> CGImage? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let pitch = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
              let bytes = CFDataCreate(nil, base.assumingMemoryBound(to: UInt8.self), height * pitch),
              let data = CGDataProvider(data: bytes)
        else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: pitch, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
                       provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    static func displayRect(for box: CGRect, in display: CGRect) -> CGRect {
        // Vision uses normalized bottom-left coordinates.
        CGRect(x: display.minX + box.minX * display.width,
               y: display.minY + (1 - box.maxY) * display.height,
               width: box.width * display.width, height: box.height * display.height)
    }

    private enum AnalysisError: Error { case invalidDisplay, rasterizationFailed }

    static func inspectEdges(_ image: CGImage, in display: CGRect) throws -> (likelyText: [CGRect], obstacles: [CGRect]) {
        // Work in greyscale at half resolution. With a 1x capture, 16 samples
        // span 32 screen points. A flat fill or a lone divider should stay clear.
        let width = (image.width + 1) / 2
        let height = (image.height + 1) / 2
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
        else { throw AnalysisError.rasterizationFailed }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let tile = 16
        let dx = display.width / CGFloat(width)
        let dy = display.height / CGFloat(height)
        let pitch = context.bytesPerRow
        var likelyText: [CGRect] = []
        var obstacles: [CGRect] = []
        defer { withExtendedLifetime(context) {} } // The context owns the pixel buffer.
        for top in stride(from: 0, to: height, by: tile) {
            let bottom = min(top + tile, height)
            for left in stride(from: 0, to: width, by: tile) {
                let right = min(left + tile, width)
                var edges = 0
                var busyRows = 0
                for y in top..<bottom {
                    let row = pixels + y * pitch
                    let above = y > 0 ? row - pitch : row
                    var transitions = 0
                    for x in left..<right {
                        let value = Int(row[x])
                        if x > 0 && abs(value - Int(row[x - 1])) > 24 {
                            transitions += 1
                            edges += 1
                        } else if abs(value - Int(above[x])) > 24 {
                            edges += 1
                        }
                    }
                    if transitions >= 4 { busyRows += 1 }
                }
                let count = (right - left) * (bottom - top)
                guard edges >= max(8, count / 10) else { continue }
                let rect = CGRect(x: display.minX + CGFloat(left) * dx, y: display.minY + CGFloat(top) * dy,
                                  width: CGFloat(right - left) * dx, height: CGFloat(bottom - top) * dy)
                obstacles.append(rect)
                if busyRows >= 2 && busyRows < bottom - top { likelyText.append(rect) }
            }
        }
        return (likelyText, obstacles)
    }
}
