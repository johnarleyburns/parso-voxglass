import Foundation
import Testing
@testable import VoxglassCore

@Suite struct RemoteAudioDurationProbeTests {
    private func mp3Frame(withInfoFrames frames: UInt32?) -> Data {
        // MPEG-1 Layer III, 128 kbps, 44.1 kHz, joint stereo, no CRC.
        // Frame length: 1152 / 8 * 128000 / 44100 = 417 bytes.
        var frame = Data(count: 417)
        frame[0] = 0xFF
        frame[1] = 0xFB
        frame[2] = 0x90
        frame[3] = 0x64
        if let frames {
            // Side information is 32 bytes for MPEG-1 non-mono.
            let marker = 4 + 32
            frame.replaceSubrange(marker..<(marker + 4), with: Data("Info".utf8))
            frame[marker + 7] = 0x01 // flags: frame count present
            frame[marker + 8] = UInt8(truncatingIfNeeded: frames >> 24)
            frame[marker + 9] = UInt8(truncatingIfNeeded: frames >> 16)
            frame[marker + 10] = UInt8(truncatingIfNeeded: frames >> 8)
            frame[marker + 11] = UInt8(truncatingIfNeeded: frames)
        }
        return frame
    }

    @Test func readsXingInfoFrameCountInsteadOfGuessingBitrate() {
        let frame = mp3Frame(withInfoFrames: 1_000)
        var data = frame
        data.append(frame)
        let seconds = RemoteAudioDurationProbe.durationFromFirstFrame(
            data,
            totalBytes: 10_000_000
        )
        // 1000 frames * 1152 samples / 44100 Hz
        #expect(abs((seconds ?? 0) - 26.1224) < 0.01)
    }

    @Test func fallsBackToConstantBitrateLength() {
        let frame = mp3Frame(withInfoFrames: nil)
        var data = frame
        data.append(frame)
        let frameCount = 1_000
        let total = Int64(frame.count * frameCount)
        let seconds = RemoteAudioDurationProbe.durationFromFirstFrame(
            data,
            totalBytes: total
        )
        // (417000 bytes * 8) / 128000 bps
        #expect(abs((seconds ?? 0) - 26.0625) < 0.01)
    }

    @Test func parsesContentRangeTotal() {
        #expect(RemoteAudioDurationProbe.contentRangeTotal("bytes 0-16383/3284992") == 3_284_992)
        #expect(RemoteAudioDurationProbe.contentRangeTotal("bytes 0-1/*") == nil)
        #expect(RemoteAudioDurationProbe.contentRangeTotal(nil) == nil)
    }
}
