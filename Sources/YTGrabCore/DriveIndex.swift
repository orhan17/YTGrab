import Foundation

/// Which YouTube videos are on a drive, read from the link yt-dlp writes into every file's tags:
/// the TXXX "purl" or "comment" frame (or COMM) in MP3, ©cmt in MP4. The video's description is
/// in the tags too and may link to other videos, so only these fields are read.
public enum DriveIndex {
    public enum Kind: String, Sendable { case audio, video }

    public struct Entry: Sendable, Equatable {
        public let id: String
        public let kind: Kind
        public let path: String
    }

    static let kinds: [String: Kind] = ["mp3": .audio, "m4a": .audio, "mp4": .video, "m4v": .video, "mov": .video]

    public static func scan(_ root: String) throws -> [Entry] {
        let fd = try DriveCleaner.openFolder(root)
        defer { close(fd) }
        var found: [Entry] = []
        var problems: [DriveCleaner.Problem] = []
        DriveCleaner.walk(fd, path: root, top: true, problems: &problems) { folder, path, name in
            let ext = (path as NSString).pathExtension.lowercased()
            guard !DriveCleaner.isAppleDouble(name), let kind = kinds[ext] else { return }
            let file = openat(folder, name, O_RDONLY | O_CLOEXEC)
            guard file >= 0 else { return }
            defer { close(file) }
            let reader = Reader(fd: file)
            if let link = ext == "mp3" ? id3Link(reader) : mp4Link(reader), let id = videoID(in: link) {
                found.append(Entry(id: id, kind: kind, path: path))
            }
        }
        return found
    }

    static func videoID(in link: String) -> String? {
        let canonical = Links.canonical(link.trimmingCharacters(in: .whitespacesAndNewlines))
        let prefix = "https://www.youtube.com/watch?v="
        return canonical.hasPrefix(prefix) ? String(canonical.dropFirst(prefix.count)) : nil
    }

    // MARK: MP3

    /// ID3v2.3 and v2.4. Frames are read one by one, so the cover picture is never loaded.
    static func id3Link(_ file: Reader) -> String? {
        let header = file.bytes(at: 0, count: 10)
        guard header.count == 10, header[0] == 0x49, header[1] == 0x44, header[2] == 0x33,
              header[3] == 3 || header[3] == 4
        else { return nil }
        let version = header[3]
        let end = 10 + syncsafe(header[6..<10])
        var position = 10
        if header[5] & 0x40 != 0 {
            let extended = file.bytes(at: 10, count: 4)
            guard extended.count == 4 else { return nil }
            position += version == 4 ? syncsafe(extended[...]) : bigEndian(extended[...]) + 4
        }
        while position + 10 <= end {
            let frame = file.bytes(at: Int64(position), count: 10)
            guard frame.count == 10, frame[0] != 0 else { return nil }  // zeros: padding, the tag is over
            let id = String(decoding: frame[0..<4], as: UTF8.self)
            let size = version == 4 ? syncsafe(frame[4..<8]) : bigEndian(frame[4..<8])
            guard size > 0, position + 10 + size <= end else { return nil }
            if id == "TXXX" || id == "COMM", size < 1 << 20,
               let link = textFrame(file.bytes(at: Int64(position + 10), count: size), isComment: id == "COMM"),
               videoID(in: link) != nil {
                return link
            }
            position += 10 + size
        }
        return nil
    }

    /// The value of a TXXX frame named "purl" or "comment", or of a COMM frame.
    static func textFrame(_ body: [UInt8], isComment: Bool) -> String? {
        guard let encoding = body.first else { return nil }
        let rest = Array(body.dropFirst(isComment ? 4 : 1))  // COMM also has a 3-letter language
        let wide = encoding == 1 || encoding == 2
        var cut: Int?
        var index = 0
        while index < rest.count {
            if wide {
                if index + 1 < rest.count, rest[index] == 0, rest[index + 1] == 0 { cut = index; break }
                index += 2
            } else {
                if rest[index] == 0 { cut = index; break }
                index += 1
            }
        }
        guard let cut else { return nil }
        let name = decode(Array(rest[..<cut]), encoding: encoding)
        let value = decode(Array(rest[(cut + (wide ? 2 : 1))...]), encoding: encoding)
        return isComment || name == "purl" || name == "comment" ? value : nil
    }

    static func decode(_ bytes: [UInt8], encoding: UInt8) -> String {
        let text: String?
        switch encoding {
        case 0: text = String(bytes: bytes, encoding: .isoLatin1)
        case 1: text = String(bytes: bytes, encoding: .utf16)
        case 2: text = String(bytes: bytes, encoding: .utf16BigEndian)
        default: text = String(bytes: bytes, encoding: .utf8)
        }
        return (text ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
    }

    // MARK: MP4

    static func mp4Link(_ file: Reader) -> String? {
        guard let moov = child(file, of: 0..<file.size, type: "moov"),
              let udta = child(file, of: moov, type: "udta"),
              var meta = child(file, of: udta, type: "meta")
        else { return nil }
        // meta is usually a full box: 4 bytes of version and flags come before its children.
        if file.bytes(at: meta.lowerBound + 4, count: 4) != Array("hdlr".utf8) {
            meta = (meta.lowerBound + 4)..<meta.upperBound
        }
        guard let list = child(file, of: meta, type: "ilst"),
              let comment = child(file, of: list, type: "\u{A9}cmt"),
              let data = child(file, of: comment, type: "data"),
              data.count > 8, data.count < 1 << 16
        else { return nil }
        // data: 4 bytes of type, 4 of locale, then the text.
        return String(decoding: file.bytes(at: data.lowerBound + 8, count: Int(data.count) - 8), as: UTF8.self)
    }

    /// The contents of the first box of `type` among the boxes that fill `range`.
    static func child(_ file: Reader, of range: Range<Int64>, type: String) -> Range<Int64>? {
        // ©cmt's first byte is 0xA9 in the file, not its UTF-8 form.
        let wanted = type.unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) }
        var position = range.lowerBound
        while position + 8 <= range.upperBound {
            let header = file.bytes(at: position, count: 16)
            guard header.count >= 8 else { return nil }
            var size = Int64(bigEndian(header[0..<4]))
            var headerSize: Int64 = 8
            if size == 1 {
                guard header.count == 16 else { return nil }
                size = Int64(bigEndian(header[8..<12])) << 32 | Int64(bigEndian(header[12..<16]))
                headerSize = 16
            } else if size == 0 {
                size = range.upperBound - position
            }
            guard size >= headerSize, position + size <= range.upperBound else { return nil }
            if Array(header[4..<8]) == wanted { return (position + headerSize)..<(position + size) }
            position += size
        }
        return nil
    }

    // MARK: Reading

    struct Reader {
        let fd: Int32

        var size: Int64 {
            var info = stat()
            return fstat(fd, &info) == 0 ? Int64(info.st_size) : 0
        }

        func bytes(at offset: Int64, count: Int) -> [UInt8] {
            guard count > 0 else { return [] }
            var buffer = [UInt8](repeating: 0, count: count)
            let read = buffer.withUnsafeMutableBytes { pread(fd, $0.baseAddress, count, off_t(offset)) }
            return read > 0 ? Array(buffer.prefix(read)) : []
        }
    }

    static func bigEndian(_ bytes: ArraySlice<UInt8>) -> Int {
        bytes.reduce(0) { $0 << 8 | Int($1) }
    }

    static func syncsafe(_ bytes: ArraySlice<UInt8>) -> Int {
        bytes.reduce(0) { $0 << 7 | Int($1 & 0x7F) }
    }
}
