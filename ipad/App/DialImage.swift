import AVFoundation
import UIKit

/// Draws the page's dial as a video frame, using the same units as its SVG.
enum DialImage {
    static let pixels = 720

    private static let ink = UIColor(red: 0x3d / 255, green: 0x3b / 255, blue: 0x57 / 255, alpha: 1)
    private static let caseColor = UIColor(red: 0x8d / 255, green: 0xd6 / 255, blue: 1, alpha: 1)
    private static let disc = UIColor(red: 1, green: 0x85 / 255, blue: 0x85 / 255, alpha: 1)

    static func draw(left: TimeInterval, done: Bool, in context: CGContext) {
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }

        // The dial is 120 units wide and the case adds 5% on each side.
        let scale = CGFloat(pixels) * 0.9 / 120
        context.translateBy(x: CGFloat(pixels) / 2, y: CGFloat(pixels) / 2)
        context.scaleBy(x: scale, y: -scale)

        caseColor.setFill()
        UIRectFill(CGRect(x: -70, y: -70, width: 140, height: 140))
        UIColor.white.setFill()
        UIBezierPath(roundedRect: CGRect(x: -60, y: -60, width: 120, height: 120), cornerRadius: 22.8).fill()

        disc.setFill()
        circle(38).fill()
        UIColor.white.setFill()
        let fraction = left / Countdown.hour
        if fraction >= 1 {
            circle(38.6).fill()
        } else if fraction > 0 {
            let wedge = UIBezierPath()
            wedge.move(to: .zero)
            wedge.addArc(withCenter: .zero, radius: 38.6, startAngle: -.pi / 2,
                         endAngle: -.pi / 2 + fraction * 2 * .pi, clockwise: true)
            wedge.close()
            wedge.fill()
        }

        ink.setStroke()
        for minute in 0..<60 {
            let major = minute % 5 == 0
            let angle = CGFloat(minute) * .pi / 30
            let x = sin(angle), y = -cos(angle), from: CGFloat = major ? 37 : 39
            let line = UIBezierPath()
            line.move(to: CGPoint(x: x * from, y: y * from))
            line.addLine(to: CGPoint(x: x * 43, y: y * 43))
            line.lineWidth = major ? 1.5 : 0.7
            line.lineCapStyle = .round
            line.stroke()
            if major { write("\(minute)", size: 9.5, at: CGPoint(x: x * 51, y: y * 51)) }
        }

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -0.6 * scale), blur: 4 * scale,
                          color: ink.withAlphaComponent(0.35).cgColor)
        UIColor.white.setFill()
        circle(12).fill()
        context.restoreGState()

        if done {
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: -31, y: -9, width: 62, height: 18), cornerRadius: 9).fill()
            write("Time's up", size: 11, at: .zero)
        }
    }

    private static func circle(_ radius: CGFloat) -> UIBezierPath {
        UIBezierPath(ovalIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
    }

    private static func write(_ text: String, size: CGFloat, at center: CGPoint) {
        let system = UIFont.systemFont(ofSize: size, weight: .semibold)
        let font = system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? system
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        let box = string.size()
        string.draw(at: CGPoint(x: center.x - box.width / 2, y: center.y - box.height / 2))
    }

    /// A frame to be shown as soon as it arrives.
    static func frame(left: TimeInterval, done: Bool) -> CMSampleBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let options = [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreate(nil, pixels, pixels, kCVPixelFormatType_32BGRA, options, &pixelBuffer)
        guard let pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(pixelBuffer), width: pixels, height: pixels,
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        if let context { draw(left: left, done: done, in: context) }
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

        guard let format = try? CMVideoFormatDescription(imageBuffer: pixelBuffer) else { return nil }
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        guard let sample = try? CMSampleBuffer(imageBuffer: pixelBuffer, formatDescription: format, sampleTiming: timing),
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary]
        else { return nil }
        attachments.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        return sample
    }
}
