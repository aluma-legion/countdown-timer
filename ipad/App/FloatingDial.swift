import AVKit
import UIKit

/// The dial in a Picture in Picture window, the only thing iPadOS lets an app float over others.
final class FloatingDial: UIView, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    var countdown = Countdown() {
        didSet { if countdown != oldValue { redraw(); controller?.invalidatePlaybackState() } }
    }
    var onPlayPause: (Bool) -> Void = { _ in }

    private var controller: AVPictureInPictureController?
    private var shownSecond: Int?

    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    private var display: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        display.videoGravity = .resizeAspect
        redraw()
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let controller = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: display, playbackDelegate: self))
        controller.delegate = self
        controller.requiresLinearPlayback = true                        // no skip buttons
        controller.canStartPictureInPictureAutomaticallyFromInline = true   // float when leaving the app
        self.controller = controller
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive { controller.stopPictureInPicture() } else { controller.startPictureInPicture() }
    }

    func stop() { controller?.stopPictureInPicture() }

    /// Call often; it only draws when the time shown has changed.
    func tick() {
        if Int(countdown.left()) != shownSecond { redraw() }
    }

    func redraw() {
        let left = countdown.left()
        shownSecond = Int(left)
        let renderer = display.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        if let frame = DialImage.frame(left: left, done: countdown.done) { renderer.enqueue(frame) }
    }

    // MARK: Picture in Picture

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) { onPlayPause(playing) }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool { !countdown.running }

    // An endless range means live video, which has no progress bar.
    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize size: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval interval: CMTime,
                                    completion: @escaping () -> Void) { completion() }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void) { done(true) }

    func pictureInPictureController(_ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        NSLog("Could not float the dial: %@", error.localizedDescription)
    }
}
