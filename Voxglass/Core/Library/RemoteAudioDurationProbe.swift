import AVFoundation
import Foundation

/// Fast duration probe for remote MP3 chapters. Reading two small HTTP ranges
/// (the ID3 header and the first audio frame) avoids one full AVAsset load per
/// chapter, which made long Wolne/Liber Liber imports feel stuck. AVFoundation
/// remains the fallback for anything this parser does not recognize.
public enum RemoteAudioDurationProbe {
    private static let rangeSize = 16 * 1024
    /// Large ID3 tags are common on Liber Liber recordings (often ~1 MB).
    private static let maxID3Bytes = 16 * 1024 * 1024
    private static let maxConcurrentProbes = 6

    public static func duration(
        for url: URL,
        session: URLSession = .shared
    ) async -> TimeInterval? {
        if url.pathExtension.lowercased() == "mp3",
           let seconds = await mp3Duration(for: url, session: session) {
            return seconds
        }
        return await avDuration(for: url)
    }

    public static func durations(
        for urls: [URL],
        session: URLSession = .shared
    ) async -> [URL: TimeInterval] {
        guard !urls.isEmpty else { return [:] }
        var result: [URL: TimeInterval] = [:]
        var start = 0
        while start < urls.count {
            let end = min(start + maxConcurrentProbes, urls.count)
            let batch = Array(urls[start..<end])
            await withTaskGroup(of: (URL, TimeInterval?).self) { group in
                for url in batch {
                    group.addTask {
                        (url, await Self.duration(for: url, session: session))
                    }
                }
                for await (url, seconds) in group {
                    if let seconds { result[url] = seconds }
                }
            }
            start = end
        }
        return result
    }

    // MARK: - MP3 ranges

    private struct RangeResult {
        var data: Data
        var totalBytes: Int64?
    }

    private static func mp3Duration(for url: URL, session: URLSession) async -> TimeInterval? {
        guard let first = await range(
            url: url,
            lower: 0,
            upper: rangeSize - 1,
            session: session
        ) else { return nil }

        var searchData = first.data
        var searchOffset = 0
        var audioStart: Int64 = 0

        if searchData.count >= 10, searchData.prefix(3) == Data("ID3".utf8) {
            let tagSize = id3v2Size(searchData)
            guard tagSize > 0, tagSize <= maxID3Bytes else { return nil }
            audioStart = Int64(tagSize)
            if tagSize >= searchData.count {
                guard let audioRange = await range(
                    url: url,
                    lower: tagSize,
                    upper: tagSize + 64 * 1024 - 1,
                    session: session
                ) else { return nil }
                searchData = audioRange.data
                searchOffset = 0
            } else {
                searchOffset = tagSize
            }
        }

        guard let frame = findFrame(in: searchData, from: searchOffset) else { return nil }
        let absoluteFrameOffset = audioStart + Int64(frame.offset - searchOffset)

        if let frameCount = xingFrameCount(in: searchData, frame: frame) {
            let seconds = Double(frameCount) * Double(frame.samplesPerFrame)
                / Double(frame.sampleRate)
            if seconds.isFinite, seconds > 0 { return seconds }
        }

        // CBR fallback: the first frame's bitrate is used for the remainder of
        // the file. Both current direct libraries publish MP3 recordings that
        // either carry Info/Xing or are constant-bitrate.
        guard let totalBytes = first.totalBytes ?? Int64(exactly: first.data.count),
              totalBytes > absoluteFrameOffset else { return nil }
        let audioBytes = totalBytes - absoluteFrameOffset
        let seconds = Double(audioBytes) * 8 / (Double(frame.bitrateKbps) * 1_000)
        guard seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }

    private struct MP3Frame {
        var offset: Int
        var bitrateKbps: Int
        var sampleRate: Int
        var samplesPerFrame: Int
        var frameLength: Int
        var channelMode: Int
        var hasCRC: Bool
        var version: Int // 1, 2, or 25
        var isLayerIII: Bool
    }

    private static func findFrame(in data: Data, from start: Int) -> MP3Frame? {
        guard start >= 0, start + 4 <= data.count else { return nil }
        var offset = start
        while offset + 4 <= data.count {
            if let frame = parseFrame(data, at: offset) {
                let nextOffset = offset + frame.frameLength
                if nextOffset + 4 <= data.count {
                    if parseFrame(data, at: nextOffset) != nil {
                        return frame
                    }
                } else if xingFrameCount(in: data, frame: frame) != nil {
                    return frame
                }
            }
            offset += 1
        }
        return nil
    }

    private static func parseFrame(_ data: Data, at offset: Int) -> MP3Frame? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        let b0 = data[offset]
        let b1 = data[offset + 1]
        let b2 = data[offset + 2]
        let b3 = data[offset + 3]
        guard b0 == 0xFF, (b1 & 0xE0) == 0xE0 else { return nil }

        let versionBits = Int((b1 >> 3) & 0x03)
        let layerBits = Int((b1 >> 1) & 0x03)
        guard layerBits == 0x01 else { return nil } // Layer III only
        let version: Int
        let sampleRates: [Int]
        switch versionBits {
        case 0: version = 25; sampleRates = [11_025, 12_000, 8_000, 0]
        case 2: version = 2; sampleRates = [22_050, 24_000, 16_000, 0]
        case 3: version = 1; sampleRates = [44_100, 48_000, 32_000, 0]
        default: return nil
        }

        let bitrateIndex = Int((b2 >> 4) & 0x0F)
        let sampleRateIndex = Int((b2 >> 2) & 0x03)
        let padding = Int((b2 >> 1) & 0x01)
        guard bitrateIndex > 0, bitrateIndex < 15 else { return nil }
        let bitrateKbps: Int
        if version == 1 {
            let table = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0]
            bitrateKbps = table[bitrateIndex]
        } else {
            let table = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0]
            bitrateKbps = table[bitrateIndex]
        }
        let sampleRate = sampleRates[sampleRateIndex]
        guard bitrateKbps > 0, sampleRate > 0 else { return nil }
        let samplesPerFrame = version == 1 ? 1_152 : 576
        let frameLength = samplesPerFrame / 8 * bitrateKbps * 1_000 / sampleRate + padding
        guard frameLength > 4 else { return nil }

        return MP3Frame(
            offset: offset,
            bitrateKbps: bitrateKbps,
            sampleRate: sampleRate,
            samplesPerFrame: samplesPerFrame,
            frameLength: frameLength,
            channelMode: Int((b3 >> 6) & 0x03),
            hasCRC: (b1 & 0x01) == 0,
            version: version,
            isLayerIII: true
        )
    }

    private static func xingFrameCount(in data: Data, frame: MP3Frame) -> UInt32? {
        let sideInfoSize: Int
        if frame.version == 1 {
            sideInfoSize = frame.channelMode == 3 ? 17 : 32
        } else {
            sideInfoSize = frame.channelMode == 3 ? 9 : 17
        }
        let markerOffset = frame.offset + 4 + (frame.hasCRC ? 2 : 0) + sideInfoSize
        guard markerOffset + 12 <= data.count else { return nil }
        let marker = String(decoding: data[markerOffset..<(markerOffset + 4)], as: UTF8.self)
        guard marker == "Xing" || marker == "Info" else { return nil }
        let flags = UInt32(data[markerOffset + 4]) << 24
            | UInt32(data[markerOffset + 5]) << 16
            | UInt32(data[markerOffset + 6]) << 8
            | UInt32(data[markerOffset + 7])
        guard flags & 0x1 != 0 else { return nil }
        let count = UInt32(data[markerOffset + 8]) << 24
            | UInt32(data[markerOffset + 9]) << 16
            | UInt32(data[markerOffset + 10]) << 8
            | UInt32(data[markerOffset + 11])
        return count > 0 ? count : nil
    }

    private static func id3v2Size(_ data: Data) -> Int {
        guard data.count >= 10 else { return 0 }
        let size = (Int(data[6] & 0x7F) << 21)
            | (Int(data[7] & 0x7F) << 14)
            | (Int(data[8] & 0x7F) << 7)
            | Int(data[9] & 0x7F)
        var total = 10 + size
        // ID3v2.4 optional footer.
        if data[5] & 0x10 != 0 { total += 10 }
        return total
    }

    private static func range(
        url: URL,
        lower: Int,
        upper: Int,
        session: URLSession
    ) async -> RangeResult? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("bytes=\(lower)-\(upper)", forHTTPHeaderField: "Range")
        request.setValue("Voxglass/1.1 (iOS; duration probe)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty else { return nil }
            let total = Self.contentRangeTotal(http.value(forHTTPHeaderField: "Content-Range"))
                ?? (http.statusCode == 200 ? Int64(data.count) : nil)
            return RangeResult(data: data, totalBytes: total)
        } catch {
            return nil
        }
    }

    /// Test seam for the frame/Xing parser: `data` starts at the first audio
    /// frame and `totalBytes` is the whole MP3 file size.
    static func durationFromFirstFrame(_ data: Data, totalBytes: Int64?) -> TimeInterval? {
        guard let frame = findFrame(in: data, from: 0) else { return nil }
        if let frameCount = xingFrameCount(in: data, frame: frame) {
            let seconds = Double(frameCount) * Double(frame.samplesPerFrame)
                / Double(frame.sampleRate)
            if seconds.isFinite, seconds > 0 { return seconds }
        }
        guard let totalBytes, totalBytes > Int64(frame.offset) else { return nil }
        let audioBytes = totalBytes - Int64(frame.offset)
        let seconds = Double(audioBytes) * 8 / (Double(frame.bitrateKbps) * 1_000)
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    static func contentRangeTotal(_ value: String?) -> Int64? {
        guard let value,
              let slash = value.lastIndex(of: "/") else { return nil }
        let total = String(value[value.index(after: slash)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return total == "*" ? nil : Int64(total)
    }

    // MARK: - AVFoundation fallback

    private static func avDuration(for url: URL) async -> TimeInterval? {
        guard let duration = try? await AVURLAsset(url: url).load(.duration) else {
            return nil
        }
        let seconds = duration.seconds
        guard seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }
}
