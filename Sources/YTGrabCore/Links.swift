import Foundation

public enum Links {
    private static let link = try! NSRegularExpression(
        pattern: #"https?://([a-z]+\.)?(youtube\.com|youtu\.be)/[^\s,"<>]+"#, options: .caseInsensitive)

    private static let videoID = [
        #"^https?://([a-z]+\.)?youtu\.be/([A-Za-z0-9_-]{11})"#,
        #"^https?://([a-z]+\.)?youtube\.com/(?:shorts|live|embed)/([A-Za-z0-9_-]{11})"#,
        #"^https?://([a-z]+\.)?youtube\.com/watch\?(?:.*&)?v=([A-Za-z0-9_-]{11})"#,
    ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    private static let playlistID = try! NSRegularExpression(
        pattern: #"^https?://([a-z]+\.)?youtube\.com/playlist\?(?:.*&)?list=([A-Za-z0-9_-]+)"#, options: .caseInsensitive)

    /// YouTube links found in any text: one per line, space separated or glued together.
    /// A video written two different ways is returned once.
    public static func extract(from text: String) -> [String] {
        let spaced = text.replacingOccurrences(of: "http", with: "\nhttp")
        var seen = Set<String>()
        return link.matches(in: spaced, range: NSRange(spaced.startIndex..., in: spaced)).compactMap { match in
            let found = canonical(String(spaced[Range(match.range, in: spaced)!]))
            return seen.insert(found).inserted ? found : nil
        }
    }

    /// A link to one video becomes https://www.youtube.com/watch?v=ID, a playlist link
    /// https://www.youtube.com/playlist?list=ID. A video opened from a playlist (watch?v=...&list=...)
    /// stays one video. Keep in sync with the sed rules in Resources/ytgrab.
    public static func canonical(_ link: String) -> String {
        if let match = playlistID.firstMatch(in: link, range: NSRange(link.startIndex..., in: link)),
           let id = Range(match.range(at: 2), in: link) {
            return "https://www.youtube.com/playlist?list=" + link[id]
        }
        for regex in videoID {
            if let match = regex.firstMatch(in: link, range: NSRange(link.startIndex..., in: link)),
               let id = Range(match.range(at: 2), in: link) {
                return "https://www.youtube.com/watch?v=" + link[id]
            }
        }
        return link
    }

    public static func isPlaylist(_ link: String) -> Bool { link.contains("/playlist?list=") }
}
