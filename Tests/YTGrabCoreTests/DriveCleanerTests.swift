// No Foundation here either (see OutputTests.swift): the test drive is built with Darwin calls.
import Darwin
import Testing
@testable import YTGrabCore

/// A folder that looks like a USB drive after a Mac has used it.
private func makeDrive() -> String {
    var template = Array("\(String(cString: getenv("TMPDIR")))ytgrab-test-XXXXXX".utf8CString)
    let root = template.withUnsafeMutableBufferPointer { String(cString: mkdtemp($0.baseAddress!)!) }
    let files = [
        "Music/song.mp3", "Music/._song.mp3",
        // Written decomposed (NFD), the way macOS lists names on FAT and exFAT drives.
        "Music/Mille\u{301}naire.mp3", "Music/._Mille\u{301}naire.mp3",
        "Music/Faf Larage ⧸ Taïro.mp3", "Music/._Faf Larage ⧸ Taïro.mp3",
        "Music/.DS_Store", ".DS_Store", "Video/clip.MP4", "Video/._.DS_Store",
        "Music/notes.txt", "Music/x._y.mp3", "Music/.DS_Store.bak",
        ".fseventsd/0000000000000001", ".fseventsd/fseventsd-uuid",
        ".metadata_never_index",
        ".Spotlight-V100/._store", ".Trashes/._trash", "System Volume Information/._keep",
    ]
    for file in files {
        var path = root
        for folder in file.split(separator: "/").dropLast() {
            path += "/" + folder
            mkdir(path, 0o755)
        }
        let fd = open(root + "/" + file, O_CREAT | O_WRONLY, 0o644)
        _ = write(fd, "x", 1)
        close(fd)
    }
    return root
}

private func exists(_ path: String) -> Bool { access(path, F_OK) == 0 }

private func removeDrive(_ root: String) {
    let slash = root.lastIndex(of: "/")!
    let parent = open(String(root[..<slash]), O_RDONLY | O_DIRECTORY)
    _ = DriveCleaner.removeFolder(parent, Array(String(root[root.index(after: slash)...]).utf8CString), path: root)
    close(parent)
}

@Test func findsTracksAndJunk() throws {
    let root = makeDrive()
    defer { removeDrive(root) }
    let scan = try DriveCleaner.scan(root)
    // song, Millénaire, Faf Larage ⧸ Taïro, clip.MP4; x._y.mp3 is a track too: only the prefix counts.
    #expect(scan.tracks == 5)
    #expect(scan.appleDouble.count == 4)
    #expect(scan.dsStore.count == 2)
    #expect(scan.hasFseventsd)
    #expect(scan.junkCount == 7)
    #expect(scan.problems.isEmpty)
}

@Test func removesJunkAndKeepsEverythingElse() throws {
    let root = makeDrive()
    defer { removeDrive(root) }
    let report = try DriveCleaner.clean(root)
    #expect(report.removed == 7)
    #expect(report.failures.isEmpty)
    #expect(report.leftovers.isEmpty)
    #expect(report.tracksKept)
    #expect(report.after.junkCount == 0)
    #expect(report.succeeded)
    #expect(!exists(root + "/Music/._Mille\u{301}naire.mp3"))
    #expect(!exists(root + "/.fseventsd"))
    for kept in [
        "Music/song.mp3", "Music/Mille\u{301}naire.mp3", "Music/notes.txt", "Music/x._y.mp3", "Music/.DS_Store.bak",
        ".metadata_never_index", ".Spotlight-V100/._store", ".Trashes/._trash", "System Volume Information/._keep",
    ] {
        #expect(exists(root + "/" + kept), "\(kept) must stay")
    }
}

@Test func tidiesOneFolderAfterDownloads() throws {
    let root = makeDrive()
    defer { removeDrive(root) }
    let result = try DriveCleaner.removeAppleDouble(in: root + "/Music")
    #expect(result.removed == 3)
    #expect(result.failures.isEmpty)
    #expect(exists(root + "/Video/._.DS_Store"))
    #expect(exists(root + "/Music/.DS_Store"))
}

@Test func matchesOnlyThePrefixAndTheExactName() {
    func name(_ text: String) -> [CChar] { Array(text.utf8CString) }
    #expect(DriveCleaner.isAppleDouble(name("._song.mp3")))
    #expect(DriveCleaner.isAppleDouble(name("._.DS_Store")))
    #expect(!DriveCleaner.isAppleDouble(name("._")))
    #expect(!DriveCleaner.isAppleDouble(name("x._song.mp3")))
    #expect(DriveCleaner.isDSStore(name(".DS_Store")))
    #expect(!DriveCleaner.isDSStore(name(".DS_Store.bak")))
}
