import Foundation
import PiPCore
import ScreenCaptureKit

/// A single consumer reads the newest complete frame. Even if Vision takes
/// longer than a frame interval, old screen contents never queue up for a move.
final class LiveCapture {
    private let output = Output()
    var frames: LatestFrame { output.frames }
    private let stream: SCStream
    let player: PlayerID
    let screen: Screen

    init(player: PlayerID, screen: Screen, filter: SCContentFilter,
         configuration: SCStreamConfiguration) async throws {
        self.player = player
        self.screen = screen
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: AdjustmentMode.liveFrameRate)
        configuration.queueDepth = 3
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        stream = SCStream(filter: filter, configuration: configuration, delegate: output)
        try stream.addStreamOutput(output, type: .screen,
                                   sampleHandlerQueue: DispatchQueue(label: "PiPShift.frames", qos: .userInitiated))
        try await stream.startCapture()
    }

    func stop() async {
        try? await stream.stopCapture()
    }

    private final class Output: NSObject, SCStreamDelegate, SCStreamOutput {
        let frames = LatestFrame()

        func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                    of type: SCStreamOutputType) {
            guard type == .screen, sampleBuffer.isValid,
                  let attachments = CMSampleBufferGetSampleAttachmentsArray(
                    sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = attachments.first?[.status] as? Int,
                  let status = SCFrameStatus(rawValue: raw), status == .complete || status == .started,
                  let buffer = sampleBuffer.imageBuffer else { return }
            guard let image = ScreenAnalysis.luminance(buffer) else {
                frames.submit(.failure(CocoaError(.coderInvalidValue)))
                return
            }
            frames.submit(.success(image))
        }

        func stream(_ stream: SCStream, didStopWithError error: Error) {
            frames.submit(.failure(error))
        }
    }
}
