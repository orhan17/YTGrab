import DiskArbitration
import Foundation

/// Which volumes are USB drives, where a path's drive starts, ejecting and the log.
enum Drives {
    enum Kind { case external, diskImage, internalDisk, unknown }

    /// USB sticks and external disks; not the startup disk, Recovery or mounted disk images.
    static func external() -> [URL] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        return urls.filter { url in
            url.path.hasPrefix("/Volumes/") && kind(of: url.path) == .external
                && FileManager.default.isWritableFile(atPath: url.path)
        }
    }

    static func kind(of root: String) -> Kind {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, URL(fileURLWithPath: root) as CFURL),
              let info = DADiskCopyDescription(disk) as? [String: Any]
        else { return .unknown }
        // Mounted .dmg files have no "internal" flag at all; their model says what they are
        // (diskutil shows "Disk Image" as their protocol, DiskArbitration as their model).
        let model = info[kDADiskDescriptionDeviceModelKey as String] as? String ?? ""
        let transport = info[kDADiskDescriptionDeviceProtocolKey as String] as? String ?? ""
        if model.contains("Disk Image") || transport.contains("Disk Image") { return .diskImage }
        return info[kDADiskDescriptionDeviceInternalKey as String] as? Bool == false ? .external : .internalDisk
    }

    /// "/Volumes/USB/Music" -> "/Volumes/USB", if a volume is mounted there.
    static func root(of path: String) -> String? {
        guard path.hasPrefix("/Volumes/"),
              let name = path.dropFirst("/Volumes/".count).split(separator: "/").first
        else { return nil }
        let root = "/Volumes/" + name
        var info = statfs()
        guard statfs(root, &info) == 0 else { return nil }
        let mountPoint = withUnsafeBytes(of: info.f_mntonname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        // "Macintosh HD" in /Volumes is a link to "/".
        return mountPoint == root ? root : nil
    }

    /// Returns why ejecting failed, or nil.
    static func eject(_ root: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["eject", root]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return error.localizedDescription }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus != 0 else { return nil }
        let text = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "diskutil eject failed" : text
    }

    static let logPath = NSHomeDirectory() + "/Library/Logs/ytgrab.log"

    static func log(_ lines: [String]) {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let text = (["=== \(stamp.string(from: Date())) clean"] + lines).joined(separator: "\n") + "\n"
        if !FileManager.default.fileExists(atPath: logPath) {
            FileManager.default.createFile(atPath: logPath, contents: nil)
        }
        guard let file = FileHandle(forWritingAtPath: logPath) else { return }
        file.seekToEndOfFile()
        file.write(Data(text.utf8))
        try? file.close()
    }
}
