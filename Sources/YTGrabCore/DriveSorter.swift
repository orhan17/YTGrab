import Foundation

/// Puts the entries of every folder on a drive in A-Z order on the drive itself. Many car stereos
/// play files in the order their entries were written, not by name, so a song downloaded later
/// plays last whatever its name. Moving every entry of a folder into a temporary folder and back
/// in A-Z order writes the entries in that order; a move within a drive rewrites only the folder
/// entry, the file itself is not copied.
public enum DriveSorter {
    public struct Report: Sendable {
        /// Folders whose entries were rewritten; folders already in order are left alone.
        public var folders = 0
        public var moved = 0
        public var failures: [DriveCleaner.Problem] = []

        public init() {}
    }

    static let temporary = Array(".ytgrab-sorting".utf8CString)

    public static func sort(_ root: String) throws -> Report {
        let fd = try DriveCleaner.openFolder(root)
        defer { close(fd) }
        return sort(fd, path: root)
    }

    static func sort(_ fd: Int32, path: String) -> Report {
        var report = Report()
        sortFolder(fd, path: path, report: &report)
        return report
    }

    /// Visible files and folders. Hidden entries (.DS_Store, .metadata_never_index, Spotlight's
    /// folders) and Windows' folder stay where they are.
    static func isMovable(_ entry: DriveCleaner.Entry) -> Bool {
        entry.name.first != 0x2E && !DriveCleaner.skippedFolders.contains(DriveCleaner.text(entry.name))
    }

    /// Finder's order: "2" before "10", case and accents don't matter.
    static func inOrder(_ a: DriveCleaner.Entry, _ b: DriveCleaner.Entry) -> Bool {
        DriveCleaner.text(a.name).localizedStandardCompare(DriveCleaner.text(b.name)) == .orderedAscending
    }

    private static func sortFolder(_ fd: Int32, path: String, report: inout Report) {
        // A run that stopped halfway left entries in the temporary folder: they go back first.
        if DriveCleaner.isFolder(fd, temporary) {
            moveBack(fd, path: path, report: &report)
        }
        let entries: [DriveCleaner.Entry]
        do { entries = try DriveCleaner.entries(fd) } catch {
            report.failures.append(.init(path: path, reason: "\(error)"))
            return
        }
        let visible = entries.filter(isMovable)
        // readdir lists FAT and exFAT entries in the order they are written on the drive.
        if visible.map(\.name) != visible.sorted(by: inOrder).map(\.name) {
            rewrite(fd, visible, path: path, report: &report)
        }
        for entry in visible where entry.isFolder {
            let sub = openat(fd, entry.name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard sub >= 0 else { continue }
            sortFolder(sub, path: path + "/" + DriveCleaner.text(entry.name), report: &report)
            close(sub)
        }
    }

    private static func rewrite(_ fd: Int32, _ entries: [DriveCleaner.Entry], path: String, report: inout Report) {
        let temporaryPath = path + "/" + DriveCleaner.text(temporary)
        guard mkdirat(fd, temporary, 0o755) == 0 else {
            report.failures.append(.init(path: temporaryPath, reason: DriveCleaner.describe(errno)))
            return
        }
        let parked = openat(fd, temporary, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard parked >= 0 else {
            report.failures.append(.init(path: temporaryPath, reason: DriveCleaner.describe(errno)))
            _ = unlinkat(fd, temporary, AT_REMOVEDIR)
            return
        }
        for entry in entries {
            let code = DriveCleaner.retrying(fd, entry.name) { renameat(fd, $0, parked, $0) == 0 }
            if let code {
                report.failures.append(.init(path: path + "/" + DriveCleaner.text(entry.name), reason: DriveCleaner.describe(code)))
                // Whatever is parked goes back; the rest stays where it was.
                break
            }
        }
        close(parked)
        let failuresBefore = report.failures.count
        moveBack(fd, path: path, report: &report)
        if report.failures.count == failuresBefore {
            report.folders += 1
            report.moved += entries.count
        }
    }

    /// Moves everything from the temporary folder back in A-Z order and deletes the folder.
    private static func moveBack(_ fd: Int32, path: String, report: inout Report) {
        let temporaryPath = path + "/" + DriveCleaner.text(temporary)
        let parked = openat(fd, temporary, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard parked >= 0 else {
            report.failures.append(.init(path: temporaryPath, reason: DriveCleaner.describe(errno)))
            return
        }
        defer { close(parked) }
        let entries: [DriveCleaner.Entry]
        do { entries = try DriveCleaner.entries(parked) } catch {
            report.failures.append(.init(path: temporaryPath, reason: "\(error)"))
            return
        }
        for entry in entries.sorted(by: inOrder) {
            if let code = DriveCleaner.retrying(parked, entry.name, { renameat(parked, $0, fd, $0) == 0 }) {
                report.failures.append(.init(
                    path: temporaryPath + "/" + DriveCleaner.text(entry.name), reason: DriveCleaner.describe(code)))
            }
        }
        if unlinkat(fd, temporary, AT_REMOVEDIR) != 0 {
            report.failures.append(.init(path: temporaryPath, reason: DriveCleaner.describe(errno)))
        }
    }
}
