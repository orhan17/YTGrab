import Foundation

/// A line of ytgrab or yt-dlp output, reduced to what the app shows.
public enum OutputLine: Equatable {
    case file(String)
    case error(String)
    case started(title: String)
    case progress(Double)
    case converting
    case merging
    case retryingWithSignIn
    /// The script found the video on the target drive and didn't download it.
    case alreadyThere(String)
    case playlist(title: String)
    case item(Int, of: Int)
    case playlistDone(downloaded: Int, alreadyThere: Int, failed: Int)
    case other

    public init(_ line: String) {
        let destination = "[download] Destination: "
        if line.hasPrefix("Already on the drive: ") {
            self = .alreadyThere(String(line.dropFirst("Already on the drive: ".count)))
        } else if line.hasPrefix("[download] Downloading playlist: ") {
            self = .playlist(title: String(line.dropFirst("[download] Downloading playlist: ".count)))
        } else if let numbers = Self.numbers(in: line, after: #"^\[download\] Downloading (?:item|video) (\d+) of (\d+)"#),
                  numbers.count == 2 {
            self = .item(numbers[0], of: numbers[1])
        } else if let numbers = Self.numbers(in: line, after: #"^Playlist: (\d+) downloaded, (\d+) already on the drive, (\d+) failed"#),
                  numbers.count == 3 {
            self = .playlistDone(downloaded: numbers[0], alreadyThere: numbers[1], failed: numbers[2])
        } else if line.hasPrefix("File: ") {
            self = .file(String(line.dropFirst("File: ".count)))
        } else if line.hasPrefix("ERROR:") {
            self = .error(Self.shortError(line))
        } else if line.hasPrefix(destination) {
            self = .started(title: Self.title(fromPath: String(line.dropFirst(destination.count))))
        } else if line.hasPrefix("[download]"),
                  let number = line.range(of: #"\d+(\.\d+)?(?=%)"#, options: .regularExpression),
                  let percent = Double(line[number]) {
            self = .progress(percent / 100)
        } else if line.hasPrefix("[ExtractAudio]") {
            self = .converting
        } else if line.hasPrefix("[Merger]") {
            self = .merging
        } else if line.hasPrefix("--- sign-in needed") {
            self = .retryingWithSignIn
        } else {
            self = .other
        }
    }

    private static func numbers(in line: String, after pattern: String) -> [Int]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
        else { return nil }
        return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: line).flatMap { Int(line[$0]) } }
    }

    /// "/tmp/ytgrab/My video.f140.m4a" -> "My video"
    static func title(fromPath path: String) -> String {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return name.replacingOccurrences(of: #"\.f\d+(-\d+)?$"#, with: "", options: .regularExpression)
    }

    /// "ERROR: [youtube] abc123: Video unavailable" -> "Video unavailable"
    static func shortError(_ line: String) -> String {
        line.replacingOccurrences(of: #"^ERROR:\s*(\[[^\]]+\]\s*[\w-]+:\s*)?"#, with: "", options: .regularExpression)
    }
}

/// Cuts a byte stream into lines. yt-dlp redraws its progress with \r and ends other lines with \n.
/// Bytes are buffered rather than text, so a Cyrillic letter split between two reads stays whole.
public final class LineSplitter: @unchecked Sendable {
    private var buffer = Data()
    private let lock = NSLock()

    public init() {}

    public func feed(_ bytes: [UInt8]) -> [String] { feed(Data(bytes)) }

    public func feed(_ data: Data) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(data)
        var lines: [String] = []
        while let end = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let line = String(decoding: buffer[buffer.startIndex..<end], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...end)
            if !line.isEmpty { lines.append(line) }
        }
        return lines
    }
}
