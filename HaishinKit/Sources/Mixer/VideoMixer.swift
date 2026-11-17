import CoreImage
import CoreMedia
import Foundation

protocol VideoMixerDelegate: AnyObject {
    func videoMixer(_ videoMixer: VideoMixer<Self>, track: UInt8, didInput sampleBuffer: CMSampleBuffer)
    func videoMixer(_ videoMixer: VideoMixer<Self>, didOutput sampleBuffer: CMSampleBuffer)
}

private let kVideoMixer_lockFlags = CVPixelBufferLockFlags(rawValue: .zero)

final class VideoMixer<T: VideoMixerDelegate> {
    weak var delegate: T?
    var settings: VideoMixerSettings = .default
    // ScoreLive patch: camera frames (AVCapture output queue) and externally appended
    // frames (MediaMixer actor) call `append` concurrently, so shared state is lock-guarded.
    private let lock = NSLock()
    private var _inputFormats: [UInt8: CMFormatDescription] = [:]
    var inputFormats: [UInt8: CMFormatDescription] {
        lock.lock(); defer { lock.unlock() }
        return _inputFormats
    }
    private var _currentPixelBuffer: CVPixelBuffer?
    private var currentPixelBuffer: CVPixelBuffer? {
        get { lock.lock(); defer { lock.unlock() }; return _currentPixelBuffer }
        set { lock.lock(); _currentPixelBuffer = newValue; lock.unlock() }
    }

    func append(_ track: UInt8, sampleBuffer: CMSampleBuffer) {
        lock.lock()
        _inputFormats[track] = sampleBuffer.formatDescription
        lock.unlock()
        delegate?.videoMixer(self, track: track, didInput: sampleBuffer)
        switch settings.mode {
        case .offscreen:
            break
        case .passthrough:
            if settings.mainTrack == track {
                outputSampleBuffer(sampleBuffer)
            }
        }
    }

    func reset(_ track: UInt8) {
        lock.lock()
        _inputFormats[track] = nil
        lock.unlock()
    }

    @inline(__always)
    private func outputSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        defer {
            currentPixelBuffer = sampleBuffer.imageBuffer
        }
        guard settings.isMuted else {
            delegate?.videoMixer(self, didOutput: sampleBuffer)
            return
        }
        do {
            try sampleBuffer.imageBuffer?.mutate(kVideoMixer_lockFlags) { imageBuffer in
                try imageBuffer.copy(currentPixelBuffer)
            }
            delegate?.videoMixer(self, didOutput: sampleBuffer)
        } catch {
            logger.warn(error)
        }
    }
}
