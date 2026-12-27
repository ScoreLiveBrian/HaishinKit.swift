import AVFoundation

/// Owned by the audio mixer queue. Only the microphone converter's private
/// output is modified. Never queue capture buffers or shift the mixer clock.
final class MicrophoneDelay {
    private var history = [Int16](repeating: 0, count: 4800 * 2)
    private var cursor = 0
    private var filled = 0
    private var blend = 0
    private var rate = 0.0
    private var channels = 0

    func reset() {
        cursor = 0
        filled = 0
        blend = 0
    }

    func process(_ pcm: AVAudioPCMBuffer, enabled: Bool) {
        let hz = pcm.format.sampleRate
        let count = Int(pcm.format.channelCount)
        guard (8000...48000).contains(hz), (1...2).contains(count),
              let data = pcm.int16ChannelData else { reset(); return }
        if !enabled && blend == 0 { reset(); return }
        let length = Int((hz * 0.100).rounded())
        let fade = Int((hz * 0.010).rounded())
        if hz != rate || channels != count {
            rate = hz
            channels = count
            reset()
        }
        let stride = pcm.stride
        for frame in 0..<Int(pcm.frameLength) {
            // Pass live samples through while warming up. Never insert silence.
            if enabled && filled == length { blend = min(fade, blend + 1) }
            if !enabled { blend = max(0, blend - 1) }
            for channel in 0..<count {
                let ptr = stride == 1 ? data[channel] + frame : data[0] + frame * stride + channel
                let index = cursor * count + channel
                let sample = ptr.pointee
                if blend == fade {
                    ptr.pointee = history[index]
                } else if blend > 0 {
                    ptr.pointee = Int16((Int(sample) * (fade - blend) + Int(history[index]) * blend) / fade)
                }
                history[index] = sample
            }
            filled = min(length, filled + 1)
            cursor = cursor + 1 == length ? 0 : cursor + 1
        }
        if !enabled { reset() }
    }
}
