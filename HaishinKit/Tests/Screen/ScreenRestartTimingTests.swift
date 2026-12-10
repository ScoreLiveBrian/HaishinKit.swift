import AVFoundation
import XCTest
@testable import HaishinKit

final class ScreenRestartTimingTests: XCTestCase {
    func testCaptureBeforeFirstDisplayTickAfterResetDoesNotFreezeOutput() async throws {
        try await Task { @ScreenActor in
            for gpu in [false, true] {
                for gap in [2.0, 30.0, 90.0, 300.0] {
                    let screen = Screen()
                    screen.size = CGSize(width: 64, height: 64)
                    screen.isGPURendererEnabled = gpu
                    let frameDuration = 1.0 / 30
                    _ = try XCTUnwrap(screen.makeSampleBuffer(.init(
                        timestamp: 100, targetTimestamp: 100 + frameDuration)))
                    screen.reset()
                    for index in 0..<10 {
                        let now = 100 + gap + Double(index) * frameDuration
                        // This ordering occurs when capture resumes before display-link delivery.
                        screen.setVideoCaptureLatency(CMTime(seconds: now, preferredTimescale: 1_000_000))
                        let output = try XCTUnwrap(screen.makeSampleBuffer(.init(
                            timestamp: now, targetTimestamp: now + frameDuration)))
                        XCTAssertLessThanOrEqual(abs(output.presentationTimeStamp.seconds - now),
                                                 frameDuration + 0.001)
                    }
                }
            }
        }.value
    }

    /// Offscreen rendering restarting after passthrough (no mixer restart) must also start a new epoch.
    func testCaptureBeforeFirstDisplayTickAfterOffscreenRestartDoesNotFreezeOutput() async throws {
        try await Task { @ScreenActor in
            for gap in [2.0, 30.0, 90.0] {
                let screen = Screen()
                screen.size = CGSize(width: 64, height: 64)
                let frameDuration = 1.0 / 30
                _ = try XCTUnwrap(screen.makeSampleBuffer(.init(
                    timestamp: 100, targetTimestamp: 100 + frameDuration)))
                screen.resetTiming()
                for index in 0..<10 {
                    let now = 100 + gap + Double(index) * frameDuration
                    screen.setVideoCaptureLatency(CMTime(seconds: now, preferredTimescale: 1_000_000))
                    let output = try XCTUnwrap(screen.makeSampleBuffer(.init(
                        timestamp: now, targetTimestamp: now + frameDuration)))
                    XCTAssertLessThanOrEqual(abs(output.presentationTimeStamp.seconds - now),
                                             frameDuration + 0.001)
                }
            }
        }.value
    }
}
