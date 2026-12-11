import Foundation
import YTGrabCore

/// `YTGrab clean [--scan] [--sort] [--eject] [DRIVE]`, `YTGrab tidy FOLDER` and
/// `YTGrab index DRIVE`. The ytgrab script runs these, so Terminal and the app share the code.
enum CleanCommand {
    static func run(_ args: [String]) -> Int32 {
        switch args.first {
        case "clean": return clean(Array(args.dropFirst()))
        case "tidy": return tidy(Array(args.dropFirst()))
        case "index": return index(Array(args.dropFirst()))
        default: return usage()
        }
    }

    private static func clean(_ args: [String]) -> Int32 {
        var scanOnly = false
        var sort = false
        var eject = false
        var target: String?
        for arg in args {
            switch arg {
            case "--scan": scanOnly = true
            case "--sort": sort = true
            case "--eject": eject = true
            default:
                guard !arg.hasPrefix("-"), target == nil else { return usage() }
                target = arg
            }
        }

        let root: String
        if let target {
            guard let found = Drives.root(of: target) else { return fail("\(target) is not a drive in /Volumes") }
            guard Drives.kind(of: found) != .internalDisk else { return fail("\(found) is a disk inside the Mac, not a USB drive") }
            root = found
        } else {
            let drives = Drives.external()
            guard drives.count == 1 else {
                return fail(drives.isEmpty
                    ? "no USB drive found"
                    : "several drives are plugged in, name one: " + drives.map(\.path).joined(separator: ", "))
            }
            root = drives[0].path
        }

        do {
            if scanOnly {
                let scan = try DriveCleaner.scan(root)
                print(root)
                print(scan.summary)
                for problem in scan.problems { print("couldn't read \(problem.path): \(problem.reason)") }
                return 0
            }
            let report = try DriveCleaner.clean(root, sort: sort)
            var lines = [root] + report.lines
            if eject {
                lines.append(Drives.eject(root).map { "couldn't eject: \($0)" } ?? "ejected - you can unplug it")
            }
            lines.forEach { print($0) }
            Drives.log(lines)
            return report.succeeded ? 0 : 1
        } catch {
            return fail("\(error)")
        }
    }

    /// Removes the `._` files macOS wrote next to new downloads in one folder.
    private static func tidy(_ args: [String]) -> Int32 {
        guard args.count == 1 else { return usage() }
        do {
            let result = try DriveCleaner.removeAppleDouble(in: args[0])
            for failure in result.failures { print("couldn't delete \(failure.path): \(failure.reason)") }
            return result.failures.isEmpty ? 0 : 1
        } catch {
            return fail("\(error)")
        }
    }

    /// One line per video on the drive: ID, audio or video, path. The script skips these.
    private static func index(_ args: [String]) -> Int32 {
        guard args.count == 1 else { return usage() }
        do {
            for entry in try DriveIndex.scan(args[0]) {
                print("\(entry.id)\t\(entry.kind.rawValue)\t\(entry.path)")
            }
            return 0
        } catch {
            return fail("\(error)")
        }
    }

    private static func fail(_ message: String) -> Int32 {
        fputs("ERROR: \(message)\n", stderr)
        return 1
    }

    private static func usage() -> Int32 {
        fputs("usage: ytgrab clean [--scan] [--sort] [--eject] [DRIVE]\n", stderr)
        return 2
    }
}
