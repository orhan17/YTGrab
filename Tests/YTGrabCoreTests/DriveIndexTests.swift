// No Foundation here (see OutputTests.swift).
import Darwin
import Testing
@testable import YTGrabCore

private func tempFolder() -> String {
    var template = Array("\(String(cString: getenv("TMPDIR")))ytgrab-index-XXXXXX".utf8CString)
    return template.withUnsafeMutableBufferPointer { String(cString: mkdtemp($0.baseAddress!)!) }
}

private func write(_ bytes: [UInt8], to path: String) {
    let fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
    _ = bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    close(fd)
}

private func removeFolder(_ path: String) {
    let slash = path.lastIndex(of: "/")!
    let parent = open(String(path[..<slash]), O_RDONLY | O_DIRECTORY)
    _ = DriveCleaner.removeFolder(parent, Array(String(path[path.index(after: slash)...]).utf8CString), path: path)
    close(parent)
}

private func be32(_ value: Int) -> [UInt8] { [24, 16, 8, 0].map { UInt8((value >> $0) & 0xFF) } }

/// An ID3v2.3 frame: 4-byte id, plain big-endian size, 2 flag bytes.
private func frame(_ id: String, _ body: [UInt8]) -> [UInt8] { Array(id.utf8) + be32(body.count) + [0, 0] + body }

private func txxx(_ name: String, _ value: String) -> [UInt8] { frame("TXXX", [3] + Array(name.utf8) + [0] + Array(value.utf8)) }

private func id3(_ frames: [[UInt8]]) -> [UInt8] {
    let body = frames.flatMap { $0 } + [UInt8](repeating: 0, count: 64)
    let size = [21, 14, 7, 0].map { UInt8((body.count >> $0) & 0x7F) }
    return Array("ID3".utf8) + [3, 0, 0] + size + body + [0xFF, 0xFB, 0x90, 0x00]
}

private func box(_ type: [UInt8], _ body: [UInt8]) -> [UInt8] { be32(8 + body.count) + type + body }
private func box(_ type: String, _ body: [UInt8]) -> [UInt8] { box(Array(type.utf8), body) }

private func mp4(comment: String) -> [UInt8] {
    let data = box("data", [0, 0, 0, 1, 0, 0, 0, 0] + Array(comment.utf8))
    let list = box("ilst", box([0xA9, 0x63, 0x6D, 0x74], data))
    let meta = box("meta", [0, 0, 0, 0] + box("hdlr", [UInt8](repeating: 0, count: 25)) + list)
    let moov = box("moov", box("mvhd", [UInt8](repeating: 0, count: 100)) + box("udta", meta))
    return box("ftyp", Array("isom".utf8) + [0, 0, 2, 0]) + moov + box("mdat", [UInt8](repeating: 7, count: 50))
}

@Test func readsTheVideoLinkNotTheDescription() throws {
    let folder = tempFolder()
    defer { removeFolder(folder) }
    // The description links to other videos and comes first, as yt-dlp writes it.
    write(id3([
        frame("TIT2", [3] + Array("Song".utf8)),
        txxx("description", "More: https://www.youtube.com/watch?v=0PT5c1z3LL8 and https://youtu.be/RRBN_4L09Mg"),
        txxx("purl", "https://www.youtube.com/watch?v=jNQXAC9IVRw"),
    ]), to: folder + "/Song.mp3")
    // UTF-16 with a byte order mark in a COMM frame.
    let link = Array("https://youtu.be/aaaaaaaaaaa".utf16).flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
    write(id3([frame("COMM", [1] + Array("eng".utf8) + [0xFF, 0xFE, 0, 0] + [0xFF, 0xFE] + link)]), to: folder + "/Other.mp3")
    write(mp4(comment: "https://www.youtube.com/watch?v=bbbbbbbbbbb"), to: folder + "/Clip.mp4")
    write(id3([txxx("description", "https://www.youtube.com/watch?v=0PT5c1z3LL8")]), to: folder + "/No link.mp3")
    write(Array("not a tag".utf8), to: folder + "/Broken.mp3")

    let found = try DriveIndex.scan(folder).sorted { $0.path < $1.path }
    #expect(found.map(\.id) == ["bbbbbbbbbbb", "aaaaaaaaaaa", "jNQXAC9IVRw"])
    #expect(found.map(\.kind) == [.video, .audio, .audio])
}

@Test func sortingKeepsEverythingAndFinishesAStoppedRun() throws {
    let folder = tempFolder()
    defer { removeFolder(folder) }
    for name in ["b.mp3", "a.mp3", ".DS_Store"] { write([1], to: folder + "/" + name) }
    // What a run stopped halfway leaves behind.
    mkdir(folder + "/.ytgrab-sorting", 0o755)
    write([1], to: folder + "/.ytgrab-sorting/c.mp3")

    let report = try DriveSorter.sort(folder)
    #expect(report.failures.isEmpty)
    for name in ["a.mp3", "b.mp3", "c.mp3", ".DS_Store"] {
        #expect(access(folder + "/" + name, F_OK) == 0, "\(name) must be there")
    }
    #expect(access(folder + "/.ytgrab-sorting", F_OK) != 0)
}

@Test func listsTheSameFolderTwice() throws {
    let folder = tempFolder()
    defer { removeFolder(folder) }
    write([1], to: folder + "/a.mp3")
    let fd = open(folder, O_RDONLY | O_DIRECTORY)
    defer { close(fd) }
    // A copied descriptor shares its read position: without rewinding, the second list is empty.
    #expect(try DriveCleaner.entries(fd).count == 1)
    #expect(try DriveCleaner.entries(fd).count == 1)
}
