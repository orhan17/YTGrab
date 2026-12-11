import Foundation

/// Finds and removes what macOS leaves on USB drives: AppleDouble `._name` files, `.DS_Store` and
/// the `.fseventsd` folder. Car stereos and TVs list `._song.mp3` as a separate, broken track.
///
/// The walk uses `readdir`, not FileManager: on FAT and exFAT drives the kernel hides `._` files
/// from the API FileManager lists folders with, so it would find nothing to clean.
/// Every file is deleted by the name `readdir` returned for it, relative to its open folder.
public enum DriveCleaner {
    /// Never entered. Spotlight's and the Trash's folders can't be read anyway; the third is Windows'.
    public static let skippedFolders: Set<String> = [".Spotlight-V100", ".Trashes", "System Volume Information"]

    static let mediaExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "wma", "aif", "aiff", "aifc",
        "mp4", "m4v", "mov", "mkv", "avi", "webm",
    ]

    public struct Problem: Sendable, Equatable {
        public let path: String
        public let reason: String

        public init(path: String, reason: String) {
            self.path = path
            self.reason = reason
        }
    }

    public struct Scan: Sendable {
        /// Audio and video files.
        public var tracks = 0
        public var appleDouble: [String] = []
        public var dsStore: [String] = []
        public var hasFseventsd = false
        /// Space the junk takes on the drive.
        public var junkBytes: Int64 = 0
        /// Folders the walk couldn't read.
        public var problems: [Problem] = []

        public var junkCount: Int { appleDouble.count + dsStore.count + (hasFseventsd ? 1 : 0) }

        public init() {}
    }

    public struct Report: Sendable {
        public let root: String
        public let before: Scan
        public let after: Scan
        public let removed: Int
        public let failures: [Problem]
        public let freedBytes: Int64
        /// `._` files the second walk still found, with the error deleting each one gave.
        public let leftovers: [Problem]
        /// Set when the folders were also put in A-Z order.
        public let sorted: DriveSorter.Report?

        public init(
            root: String, before: Scan, after: Scan, removed: Int, failures: [Problem], freedBytes: Int64,
            leftovers: [Problem], sorted: DriveSorter.Report? = nil
        ) {
            self.root = root
            self.before = before
            self.after = after
            self.removed = removed
            self.failures = failures
            self.freedBytes = freedBytes
            self.leftovers = leftovers
            self.sorted = sorted
        }

        public var tracksKept: Bool { before.tracks == after.tracks }
        public var succeeded: Bool {
            tracksKept && failures.isEmpty && leftovers.isEmpty && (sorted?.failures.isEmpty ?? true)
        }
        /// Failures other than the leftover `._` files: .DS_Store and .fseventsd.
        public var otherFailures: [Problem] { failures.filter { failure in !leftovers.contains { $0.path == failure.path } } }
    }

    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    // MARK: Scan and clean

    public static func scan(_ root: String) throws -> Scan {
        let fd = try openFolder(root)
        defer { close(fd) }
        var scan = Scan()
        var problems: [Problem] = []
        walk(fd, path: root, top: true, problems: &problems) { folder, path, name in
            if isAppleDouble(name) {
                scan.appleDouble.append(path)
                scan.junkBytes += allocatedBytes(folder, name)
            } else if isDSStore(name) {
                scan.dsStore.append(path)
                scan.junkBytes += allocatedBytes(folder, name)
            } else if mediaExtensions.contains((path as NSString).pathExtension.lowercased()) {
                scan.tracks += 1
            }
        }
        scan.problems = problems
        scan.hasFseventsd = isFolder(fd, fseventsd)
        if scan.hasFseventsd { scan.junkBytes += folderBytes(fd, fseventsd) }
        return scan
    }

    /// `sort` also puts every folder in A-Z order on the drive (see DriveSorter).
    public static func clean(_ root: String, sort: Bool = false) throws -> Report {
        let before = try scan(root)
        let fd = try openFolder(root)
        defer { close(fd) }
        let freeBefore = freeBytes(fd)

        var removed = 0
        var failures: [Problem] = []
        var problems: [Problem] = []
        func removeJunk(counting: Bool) {
            walk(fd, path: root, top: true, problems: &problems) { folder, path, name in
                guard isAppleDouble(name) || isDSStore(name) else { return }
                if let reason = remove(folder, name) {
                    failures.append(Problem(path: path, reason: reason))
                } else if counting {
                    removed += 1
                }
            }
        }
        removeJunk(counting: true)
        if isFolder(fd, fseventsd) {
            let folderFailures = removeFolder(fd, fseventsd, path: root + "/.fseventsd")
            if folderFailures.isEmpty { removed += 1 } else { failures += folderFailures }
        }
        var sorted: DriveSorter.Report?
        if sort {
            sorted = DriveSorter.sort(fd, path: root)
            // Moving files can bring back ._ files of ones that still had extended attributes.
            removeJunk(counting: false)
        }
        sync()

        let after = try scan(root)
        let reasons = Dictionary(failures.map { ($0.path, $0.reason) }, uniquingKeysWith: { first, _ in first })
        let leftovers = after.appleDouble.map {
            Problem(path: $0, reason: reasons[$0] ?? "appeared again after cleaning")
        }
        return Report(
            root: root, before: before, after: after, removed: removed, failures: failures,
            freedBytes: max(0, freeBytes(fd) - freeBefore), leftovers: leftovers, sorted: sorted)
    }

    /// Removes the `._` files directly in one folder, for a folder that just got new downloads.
    public static func removeAppleDouble(in folder: String) throws -> (removed: Int, failures: [Problem]) {
        let fd = try openFolder(folder)
        defer { close(fd) }
        var removed = 0
        var failures: [Problem] = []
        for entry in try entries(fd) where !entry.isFolder && isAppleDouble(entry.name) {
            if let reason = remove(fd, entry.name) {
                failures.append(Problem(path: folder + "/" + text(entry.name), reason: reason))
            } else {
                removed += 1
            }
        }
        return (removed, failures)
    }

    // MARK: Names

    private static let fseventsd = Array(".fseventsd".utf8CString)
    private static let dsStore = Array(".DS_Store".utf8CString)

    /// Only the "._" prefix is compared; the rest of the name is never parsed.
    static func isAppleDouble(_ name: [CChar]) -> Bool {
        name.count > 3 && name[0] == 0x2E && name[1] == 0x5F
    }

    static func isDSStore(_ name: [CChar]) -> Bool { name == dsStore }

    /// For paths in reports only: files are always reached by their bytes, never by this text.
    static func text(_ name: [CChar]) -> String {
        String(decoding: name.dropLast().map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    // MARK: Deleting

    /// Deletes by the name readdir returned. Returns why it failed, or nil.
    static func remove(_ folder: Int32, _ name: [CChar], flags: Int32 = 0) -> String? {
        guard let code = retrying(folder, name, { unlinkat(folder, $0, flags) == 0 }) else {
            return exists(folder, name) ? "deleted, but it is still there" : nil
        }
        // Gone already: a download in the same folder removed it first.
        if code == ENOENT && !exists(folder, name) { return nil }
        return describe(code)
    }

    /// Runs `operation` with the name readdir returned. The FSKit exFAT driver of macOS 27 lists
    /// names decomposed (NFD) and finds files by them, yet unlink and rename with that very name
    /// fail with ENOENT; the precomposed name works. So when a file that is there gets ENOENT, the
    /// other form of its name is tried, but only when it leads to the same file.
    /// Returns errno, or nil on success.
    static func retrying(_ folder: Int32, _ name: [CChar], _ operation: ([CChar]) -> Bool) -> Int32? {
        if operation(name) { return nil }
        let code = errno
        guard code == ENOENT, exists(folder, name) else { return code }
        let original = text(name)
        for variant in [original.precomposedStringWithCanonicalMapping, original.decomposedStringWithCanonicalMapping] {
            let other = Array(variant.utf8CString)
            // Compared as bytes: Swift's String == treats NFC and NFD as equal.
            guard other != name, sameFile(folder, name, other) else { continue }
            if operation(other) { return nil }
        }
        return code
    }

    /// Empties a folder and deletes it; returns what couldn't be deleted.
    static func removeFolder(_ parent: Int32, _ name: [CChar], path: String) -> [Problem] {
        let fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return [Problem(path: path, reason: describe(errno))] }
        var failures: [Problem] = []
        do {
            for entry in try entries(fd) {
                let child = path + "/" + text(entry.name)
                if entry.isFolder {
                    failures += removeFolder(fd, entry.name, path: child)
                } else if let reason = remove(fd, entry.name) {
                    failures.append(Problem(path: child, reason: reason))
                }
            }
        } catch {
            failures.append(Problem(path: path, reason: "\(error)"))
        }
        close(fd)
        if failures.isEmpty, let reason = remove(parent, name, flags: AT_REMOVEDIR) {
            failures.append(Problem(path: path, reason: reason))
        }
        return failures
    }

    // MARK: Walking

    struct Entry {
        /// Exactly as readdir returned it, NUL-terminated.
        let name: [CChar]
        let isFolder: Bool
    }

    static func entries(_ folder: Int32) throws -> [Entry] {
        // closedir closes the descriptor fdopendir was given, and the caller still needs its own.
        let copy = dup(folder)
        guard copy >= 0 else { throw Failure(description: describe(errno)) }
        guard let dir = fdopendir(copy) else {
            let code = errno
            close(copy)
            throw Failure(description: describe(code))
        }
        defer { closedir(dir) }
        // The copy shares its read position with the original: after one listing it sits at the
        // end, and the next listing of the same folder would come back empty.
        rewinddir(dir)
        var result: [Entry] = []
        while true {
            errno = 0
            guard let entry = readdir(dir) else {
                if errno != 0 { throw Failure(description: describe(errno)) }
                return result
            }
            let name: [CChar] = withUnsafeBytes(of: entry.pointee.d_name) { raw in
                Array(raw.bindMemory(to: CChar.self).prefix(Int(entry.pointee.d_namlen))) + [0]
            }
            if name == [0x2E, 0] || name == [0x2E, 0x2E, 0] { continue }
            var isFolder = entry.pointee.d_type == UInt8(DT_DIR)
            if entry.pointee.d_type == UInt8(DT_UNKNOWN) {
                var info = stat()
                isFolder = fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0 && info.st_mode & S_IFMT == S_IFDIR
            }
            result.append(Entry(name: name, isFolder: isFolder))
        }
    }

    /// Calls `visit` with every file under `folder`: its open folder, its path for reports and its
    /// name as readdir returned it. Skipped folders and the top `.fseventsd` are not entered.
    /// A folder is listed in full before anything in it is visited, so visit may delete.
    static func walk(
        _ folder: Int32, path: String, top: Bool, problems: inout [Problem],
        visit: (Int32, String, [CChar]) -> Void
    ) {
        let list: [Entry]
        do { list = try entries(folder) } catch {
            problems.append(Problem(path: path, reason: "\(error)"))
            return
        }
        for entry in list {
            let child = path + "/" + text(entry.name)
            guard entry.isFolder else {
                visit(folder, child, entry.name)
                continue
            }
            if skippedFolders.contains(text(entry.name)) || (top && entry.name == fseventsd) { continue }
            let sub = openat(folder, entry.name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard sub >= 0 else {
                problems.append(Problem(path: child, reason: describe(errno)))
                continue
            }
            walk(sub, path: child, top: false, problems: &problems, visit: visit)
            close(sub)
        }
    }

    // MARK: Helpers

    static func openFolder(_ path: String) throws -> Int32 {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { throw Failure(description: "\(path): \(describe(errno))") }
        return fd
    }

    static func exists(_ folder: Int32, _ name: [CChar]) -> Bool {
        var info = stat()
        return fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0
    }

    static func isFolder(_ folder: Int32, _ name: [CChar]) -> Bool {
        var info = stat()
        return fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    static func sameFile(_ folder: Int32, _ a: [CChar], _ b: [CChar]) -> Bool {
        var first = stat(), second = stat()
        return fstatat(folder, a, &first, AT_SYMLINK_NOFOLLOW) == 0
            && fstatat(folder, b, &second, AT_SYMLINK_NOFOLLOW) == 0
            && first.st_dev == second.st_dev && first.st_ino == second.st_ino
    }

    private static func allocatedBytes(_ folder: Int32, _ name: [CChar]) -> Int64 {
        var info = stat()
        return fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0 ? Int64(info.st_blocks) * 512 : 0
    }

    private static func folderBytes(_ parent: Int32, _ name: [CChar]) -> Int64 {
        let fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return 0 }
        defer { close(fd) }
        return ((try? entries(fd)) ?? []).reduce(allocatedBytes(parent, name)) { sum, entry in
            sum + (entry.isFolder ? folderBytes(fd, entry.name) : allocatedBytes(fd, entry.name))
        }
    }

    private static func freeBytes(_ fd: Int32) -> Int64 {
        var info = statfs()
        return fstatfs(fd, &info) == 0 ? Int64(info.f_bavail) * Int64(info.f_bsize) : 0
    }

    /// "608 KB", "1.2 MB": always in English, unlike ByteCountFormatter, for the log.
    static func size(_ bytes: Int64) -> String {
        bytes < 1_000_000 ? "\(Int((Double(bytes) / 1000).rounded())) KB" : String(format: "%.1f MB", Double(bytes) / 1_000_000)
    }

    static func describe(_ code: Int32) -> String {
        "\(String(cString: strerror(code))) (errno \(code))"
    }
}

extension DriveCleaner.Scan {
    /// "330 tracks; junk: 18 ._ files, 0 .DS_Store, .fseventsd folder (19 items, 608 KB)"
    public var summary: String {
        let size = DriveCleaner.size(junkBytes)
        let folder = hasFseventsd ? ", .fseventsd folder" : ""
        return "\(tracks) tracks; junk: \(appleDouble.count) ._ files, \(dsStore.count) .DS_Store\(folder)"
            + " (\(junkCount) items, \(size))"
    }
}

extension DriveCleaner.Report {
    /// The report for the log and the command line.
    public var lines: [String] {
        let freed = DriveCleaner.size(freedBytes)
        var lines = [
            "before: \(before.summary)",
            "removed \(removed) of \(before.junkCount), freed \(freed)",
            tracksKept
                ? "tracks: \(before.tracks) before, \(after.tracks) after - none lost"
                : "TRACKS CHANGED: \(before.tracks) before, \(after.tracks) after",
        ]
        if leftovers.isEmpty {
            lines.append("no ._ files left")
        } else {
            lines.append("._ files still there: \(leftovers.count)")
            lines += leftovers.map { "  \($0.path): \($0.reason)" }
        }
        if let sorted {
            lines.append("sorted A-Z: \(sorted.folders) folders rewritten, \(sorted.moved) entries moved")
            if !sorted.failures.isEmpty {
                lines.append("not sorted: \(sorted.failures.count)")
                lines += sorted.failures.map { "  \($0.path): \($0.reason)" }
            }
        }
        if !otherFailures.isEmpty {
            lines.append("not deleted: \(otherFailures.count)")
            lines += otherFailures.map { "  \($0.path): \($0.reason)" }
        }
        let unreadable = before.problems + after.problems.filter { !before.problems.contains($0) }
        if !unreadable.isEmpty {
            lines.append("couldn't read: \(unreadable.count)")
            lines += unreadable.map { "  \($0.path): \($0.reason)" }
        }
        return lines
    }
}
