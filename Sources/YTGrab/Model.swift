import AppKit
import ServiceManagement
import YTGrabCore

struct Job: Identifiable {
    enum State { case waiting, running, done, failed }

    let id = UUID()
    let url: String
    // Taken when the link is queued, so changing the mode or folder later doesn't affect it.
    let mode: String
    let dest: String
    var state = State.waiting
    var progress = 0.0
    var phase = ""
    var title: String?
    var file: String?
    var error: String?

    var displayName: String {
        if let file { return (file as NSString).lastPathComponent }
        if let title { return title }
        return url.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "www.", with: "")
    }
}

/// Cleaning a drive goes scan first, so the user sees the numbers before anything is deleted.
enum CleanStage: Sendable {
    enum Ejected: Sendable { case done, failed(String) }

    case scanning(drive: String)
    case scanned(drive: String, root: String, scan: DriveCleaner.Scan)
    case cleaning(drive: String)
    case finished(drive: String, report: DriveCleaner.Report, ejected: Ejected?)
    case failed(drive: String, message: String)

    var isBusy: Bool {
        switch self {
        case .scanning, .cleaning: return true
        default: return false
        }
    }
}

@MainActor
final class Model: ObservableObject {
    static let parallelChoices = [1, 2, 3, 5, 8, 10]

    @Published var linksText = ""
    @Published var mode: String {
        didSet { store?.set(mode, forKey: "mode") }
    }
    @Published var dest: String {
        didSet {
            recent = Array(([dest] + recent.filter { $0 != dest }).prefix(5))
            store?.set(dest, forKey: "dest")
            store?.set(recent, forKey: "recent")
        }
    }
    @Published var parallel: Int {
        didSet {
            store?.set(parallel, forKey: "parallel")
            pump()
        }
    }
    @Published private(set) var cleaning: CleanStage?
    @Published private(set) var recent: [String]
    @Published private(set) var jobs: [Job] = []
    @Published private(set) var isPaused = false
    @Published private(set) var volumes: [URL] = []
    @Published private(set) var missingTools: [String] = []
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let store: UserDefaults?
    private var processes: [UUID: Process] = [:]
    private var cancelled: Set<UUID> = []
    private let script = Bundle.main.url(forResource: "ytgrab", withExtension: nil)
    private let logPath = Drives.logPath
    // The same folders the ytgrab script puts on its PATH.
    private let toolDirs = [NSHomeDirectory() + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]

    init(store: UserDefaults? = .standard) {
        self.store = store
        mode = store?.string(forKey: "mode") ?? "mp3"
        dest = store?.string(forKey: "dest") ?? NSHomeDirectory() + "/Downloads"
        parallel = store?.object(forKey: "parallel") as? Int ?? 3
        recent = store?.stringArray(forKey: "recent") ?? []
        refreshVolumes()
        checkTools()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshVolumes() }
            }
        }
    }

    var links: [String] { Links.extract(from: linksText) }
    var isRunning: Bool { jobs.contains { $0.state == .running || $0.state == .waiting } }
    var runningCount: Int { jobs.filter { $0.state == .running }.count }
    var finishedCount: Int { jobs.filter { $0.state == .done || $0.state == .failed }.count }
    var doneCount: Int { jobs.filter { $0.state == .done }.count }
    var failedCount: Int { jobs.filter { $0.state == .failed }.count }
    var isCleaning: Bool { cleaning?.isBusy == true }

    var destAvailable: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: dest, isDirectory: &isDirectory) && isDirectory.boolValue
            && FileManager.default.isWritableFile(atPath: dest)
    }

    // MARK: Queue

    func download() {
        let new = links.map { Job(url: $0, mode: mode, dest: dest) }
        guard !new.isEmpty else { return }
        if !isRunning { jobs.removeAll() }
        jobs += new
        linksText = ""
        pump()
    }

    func togglePause() {
        isPaused.toggle()
        for process in processes.values {
            Self.signalTree(process.processIdentifier, isPaused ? SIGSTOP : SIGCONT)
        }
        pump()
    }

    func cancel(_ job: Job) {
        switch job.state {
        case .waiting:
            jobs.removeAll { $0.id == job.id }
        case .running:
            cancelled.insert(job.id)
            if let process = processes[job.id] { Self.terminateTree(process.processIdentifier) }
        case .done, .failed:
            break
        }
    }

    /// Queues a failed link again, with the folder and mode it was first queued with.
    func retry(_ job: Job) {
        requeue(job.id)
        pump()
    }

    func retryFailed() {
        for job in jobs where job.state == .failed { requeue(job.id) }
        pump()
    }

    private func requeue(_ id: UUID) {
        update(id) { job in
            guard job.state == .failed else { return }
            job.state = .waiting
            job.progress = 0
            job.phase = ""
            job.error = nil
        }
    }

    func stopAll() {
        jobs.removeAll { $0.state == .waiting }
        for (id, process) in processes {
            cancelled.insert(id)
            Self.terminateTree(process.processIdentifier)
        }
        isPaused = false
    }

    func clearJobs() {
        if !isRunning { jobs.removeAll() }
    }

    private func pump() {
        guard !isPaused else { return }
        while runningCount < parallel, let job = jobs.first(where: { $0.state == .waiting }) {
            start(job)
        }
    }

    private func start(_ job: Job) {
        update(job.id) { $0.state = .running }
        guard let script else {
            finish(job.id, code: -1, error: String(localized: "the ytgrab script is missing from the app"))
            return
        }
        let process = Process()
        process.executableURL = script
        process.arguments = [job.mode, "-d", job.dest, job.url]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let splitter = LineSplitter()
        let id = job.id
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                // End of output: wait for the exit code here and not in terminationHandler,
                // which can fire before the last lines (with the file name) are read.
                handle.readabilityHandler = nil
                process.waitUntilExit()
                let code = process.terminationStatus
                Task { @MainActor in self?.finish(id, code: code) }
                return
            }
            let lines = splitter.feed(data)
            Task { @MainActor in self?.handle(lines, for: id) }
        }
        do {
            try process.run()
            processes[id] = process
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            finish(id, code: -1, error: String(localized: "could not start ytgrab: \(error.localizedDescription)"))
        }
    }

    private func finish(_ id: UUID, code: Int32, error: String? = nil) {
        processes[id] = nil
        let wasCancelled = cancelled.remove(id) != nil
        update(id) { job in
            if code == 0 {
                job.state = .done
                job.progress = 1
            } else {
                job.state = .failed
                job.error = wasCancelled
                    ? String(localized: "stopped")
                    : error ?? job.error ?? String(localized: "failed, see the log")
            }
        }
        pump()
    }

    private func handle(_ lines: [String], for id: UUID) {
        update(id) { job in
            for line in lines {
                switch OutputLine(line) {
                case .file(let path): job.file = path
                case .error(let message): job.error = message
                case .started(let title):
                    job.title = title
                    job.phase = String(localized: "downloading")
                case .progress(let value): job.progress = value
                case .converting: job.phase = String(localized: "converting to mp3")
                case .merging: job.phase = String(localized: "merging video and audio")
                case .retryingWithSignIn:
                    job.phase = String(localized: "private video, retrying with your Chrome sign-in")
                    job.error = nil
                case .other: break
                }
            }
        }
    }

    private func update(_ id: UUID, _ change: (inout Job) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[index])
    }

    // ytgrab runs yt-dlp, which runs ffmpeg: pausing or stopping only ytgrab would leave the
    // download going, so every signal goes to the whole tree.
    private static func signalTree(_ pid: pid_t, _ signal: Int32) {
        for process in tree(of: pid) { kill(process, signal) }
    }

    private static func terminateTree(_ pid: pid_t) {
        let all = tree(of: pid)
        for process in all { kill(process, SIGTERM) }
        // A paused process acts on SIGTERM only once it runs again.
        for process in all { kill(process, SIGCONT) }
    }

    private static func tree(of pid: pid_t) -> [pid_t] {
        var all = [pid]
        var index = 0
        while index < all.count {
            all += children(of: all[index])
            index += 1
        }
        return all
    }

    private static func children(of pid: pid_t) -> [pid_t] {
        let pgrep = Process()
        pgrep.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        pgrep.arguments = ["-P", String(pid)]
        let pipe = Pipe()
        pgrep.standardOutput = pipe
        guard (try? pgrep.run()) != nil else { return [] }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        pgrep.waitUntilExit()
        return String(decoding: output, as: UTF8.self).split(separator: "\n").compactMap { pid_t($0) }
    }

    // MARK: Drive cleaning

    /// The USB drive the folder is on, if there is one.
    var cleanableDrive: (name: String, root: String)? {
        guard let root = Drives.root(of: dest), volumes.contains(where: { $0.path == root }) else { return nil }
        return ((root as NSString).lastPathComponent, root)
    }

    func scanDrive() {
        guard let drive = cleanableDrive, !isCleaning, !isRunning else { return }
        cleaning = .scanning(drive: drive.name)
        Task.detached { [weak self] in
            let stage: CleanStage
            do {
                stage = .scanned(drive: drive.name, root: drive.root, scan: try DriveCleaner.scan(drive.root))
            } catch {
                stage = .failed(drive: drive.name, message: "\(error)")
            }
            await self?.show(stage)
        }
    }

    func cleanDrive(eject: Bool) {
        guard case let .scanned(drive, root, _) = cleaning, !isRunning else { return }
        cleaning = .cleaning(drive: drive)
        Task.detached { [weak self] in
            let stage: CleanStage
            do {
                let report = try DriveCleaner.clean(root)
                var lines = [root] + report.lines
                var ejected: CleanStage.Ejected?
                if eject {
                    if let error = Drives.eject(root) {
                        ejected = .failed(error)
                        lines.append("couldn't eject: \(error)")
                    } else {
                        ejected = .done
                        lines.append("ejected")
                    }
                }
                Drives.log(lines)
                stage = .finished(drive: drive, report: report, ejected: ejected)
            } catch {
                stage = .failed(drive: drive, message: "\(error)")
            }
            await self?.show(stage)
        }
    }

    func closeCleaning() {
        if !isCleaning { cleaning = nil }
    }

    private func show(_ stage: CleanStage) {
        cleaning = stage
        refreshVolumes()
    }

    // MARK: Folders, tools, settings

    func refreshVolumes() {
        volumes = Drives.external()
        objectWillChange.send()
    }

    func checkTools() {
        missingTools = ["yt-dlp", "ffmpeg"].filter { tool in
            !toolDirs.contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(tool)") }
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Save Here")
        panel.message = String(localized: "Where to save? USB drives are under Locations in the sidebar.")
        panel.directoryURL = URL(fileURLWithPath: destAvailable ? dest : volumes.first?.path ?? NSHomeDirectory() + "/Downloads")
        if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        if panel.runModal() == .OK, let url = panel.url { dest = url.path }
    }

    func paste() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        linksText += (linksText.isEmpty || linksText.hasSuffix("\n") ? "" : "\n") + text
    }

    func copyInstallCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("brew install yt-dlp ffmpeg", forType: .string)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("YTGrab: launch at login: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func reveal(_ path: String) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
    func openFolder() { NSWorkspace.shared.open(URL(fileURLWithPath: dest)) }
    func openLog() { NSWorkspace.shared.open(URL(fileURLWithPath: logPath)) }

    func quit() {
        stopAll()
        NSApp.terminate(nil)
    }

    nonisolated static func prettyPath(_ path: String) -> String {
        if path.hasPrefix("/Volumes/") { return String(path.dropFirst("/Volumes/".count)) }
        return path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    // MARK: Demo

    static func demo(clean: String? = nil) -> Model {
        let model = Model(store: nil)
        model.missingTools = []
        model.launchAtLogin = false
        model.dest = NSHomeDirectory() + "/Music"
        model.parallel = 3
        model.linksText = "https://www.youtube.com/watch?v=aaaaaaaaaaa\nhttps://youtu.be/bbbbbbbbbbb"
        var done = Job(url: "", mode: "mp3", dest: model.dest)
        done.state = .done
        done.file = model.dest + "/Weekend in the mountains.mp3"
        var failed = Job(url: "https://www.youtube.com/watch?v=ddddddddddd", mode: "mp3", dest: model.dest)
        failed.state = .failed
        failed.error = "Video unavailable"
        var first = Job(url: "", mode: "mp3", dest: model.dest)
        first.state = .running
        first.title = "Cooking stream, part 2"
        first.progress = 0.62
        first.phase = String(localized: "downloading")
        var second = Job(url: "", mode: "mp3", dest: model.dest)
        second.state = .running
        second.title = "Morning run by the sea"
        second.progress = 1
        second.phase = String(localized: "converting to mp3")
        let waiting = Job(url: "https://www.youtube.com/watch?v=ccccccccccc", mode: "mp3", dest: model.dest)
        model.jobs = [done, failed, first, second, waiting]
        if let clean { model.cleaning = demoCleaning(clean) }
        return model
    }

    private static func demoCleaning(_ state: String) -> CleanStage {
        var scan = DriveCleaner.Scan()
        scan.tracks = 330
        scan.appleDouble = Array(repeating: "", count: 18)
        scan.dsStore = ["", ""]
        scan.hasFseventsd = true
        scan.junkBytes = 688_128
        guard state != "scanned" else { return .scanned(drive: "NO NAME", root: "/Volumes/NO NAME", scan: scan) }
        var after = DriveCleaner.Scan()
        after.tracks = 330
        var leftovers: [DriveCleaner.Problem] = []
        if state == "leftovers" {
            let path = "/Volumes/NO NAME/ofis/._Nuttea - Millénaire (Clip officiel).mp3"
            leftovers = [DriveCleaner.Problem(path: path, reason: "Operation not permitted (errno 1)")]
            after.appleDouble = [path]
        }
        let report = DriveCleaner.Report(
            root: "/Volumes/NO NAME", before: scan, after: after, removed: 21 - leftovers.count, failures: leftovers,
            freedBytes: 688_128, leftovers: leftovers)
        return .finished(drive: "NO NAME", report: report, ejected: state == "leftovers" ? nil : .done)
    }
}
