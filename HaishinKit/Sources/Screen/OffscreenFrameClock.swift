#if os(iOS)
import Foundation
import QuartzCore

// Only the offscreen capture mixer uses this clock. Playback remains display-linked.
@ScreenActor
final class OffscreenFrameClock {
    var preferredFramesPerSecond = 30 {
        didSet {
            if timer != nil && oldValue != preferredFramesPerSecond { schedule() }
        }
    }
    private let queue = DispatchQueue(label: "HaishinKit.offscreenClock", qos: .userInitiated)
    private var timer: (any DispatchSourceTimer)?
    private var continuation: AsyncStream<DisplayLinkTime>.Continuation?
    private(set) var updateFrames = AsyncStream<DisplayLinkTime> { $0.finish() }

    func startRunning() {
        guard timer == nil else { return }
        let pair = AsyncStream.makeStream(of: DisplayLinkTime.self, bufferingPolicy: .bufferingNewest(1))
        continuation = pair.continuation
        updateFrames = pair.stream
        schedule()
    }

    private func schedule() {
        timer?.cancel()
        guard let continuation else { return }
        let period = 1.0 / Double(preferredFramesPerSecond > 0 ? preferredFramesPerSecond : 30)
        let source = DispatchSource.makeTimerSource(queue: queue)
        let origin = CACurrentMediaTime()
        source.schedule(deadline: .now() + period, repeating: period, leeway: .milliseconds(1))
        source.setEventHandler { @Sendable in
            // Snap jitter to the frame grid; skip missed slots instead of catching up.
            let slot = ((CACurrentMediaTime() - origin) / period).rounded()
            let now = origin + slot * period
            continuation.yield(.init(timestamp: now, targetTimestamp: now + period))
        }
        timer = source
        source.resume()
    }

    func stopRunning() {
        timer?.cancel()
        timer = nil
        continuation?.finish()
        continuation = nil
    }
}
#endif
