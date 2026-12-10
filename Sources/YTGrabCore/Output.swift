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
    case cleaned(files: Int, freedKB: Int, tracksBefore: Int, tracksAfter: Int)
    case ejected
    case other

    public init(_ line: String) {
        let destination = "[download] Destination: "
        if line.hasPrefix("CLEANED ") {
            let numbers = line.split(separator: " ").dropFirst().compactMap { Int($0) }
            self = numbers.count == 4
                ? .cleaned(files: numbers[0], freedKB: numbers[1], tracksBefore: numbers[2], tracksAfter: numbers[3])
                : .other
        } else if line == "EJECTED" {
            self = .ejected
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
