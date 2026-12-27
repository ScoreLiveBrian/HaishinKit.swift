import AVFoundation
import Testing
@testable import HaishinKit

@Suite struct MicrophoneDelayTests {
    @Test func timingAndSwitches() throws {
        for hz in [44100, 48000] {
            for layout in [(1, false), (2, false), (2, true)] {
                let delay = MicrophoneDelay()
                let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(hz), channels: AVAudioChannelCount(layout.0), interleaved: layout.1))
                let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
                let data = try #require(pcm.int16ChannelData)
                func buffer(_ channel: Int, _ frame: Int) -> UnsafeMutablePointer<Int16> {
                    layout.1 ? data[0] + frame * layout.0 + channel : data[channel] + frame
                }
                for block in 0..<32 {
                    let enabled = (1...19).contains(block)
                    pcm.frameLength = 1024
                    for i in 0..<1024 {
                        for ch in 0..<layout.0 {
                            buffer(ch, i).pointee = Int16((block * 1024 + i) % 30000 + 1) * (ch == 0 ? 1 : -1)
                        }
                    }
                    delay.process(pcm, enabled: enabled)
                    #expect(pcm.frameLength == 1024)
                    for i in 0..<1024 {
                        let t = block * 1024 + i
                        let v = Int(buffer(0, i).pointee)
                        if v <= 0 { Issue.record("Silence"); return }
                        if layout.0 == 2 && Int(buffer(1, i).pointee) != -v { Issue.record("Channel mismatch"); return }
                        let fade = hz / 100
                        let offset = hz / 10
                        let weight = max(0, min(fade, t - 1024 - offset + 1, 20 * 1024 + fade - t - 1))
                        let expected = t % 30000 + 1 - offset * weight / fade
                        if v != expected {
                            Issue.record("Frame \(t) at \(hz) Hz: expected \(expected), got \(v)")
                            return
                        }
                    }
                }
            }
        }
    }
}
