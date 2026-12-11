import SwiftUI
import YTGrabCore

struct PanelView: View {
    @EnvironmentObject var m: Model

    var body: some View {
        let count = m.links.count
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "YTGrab").font(.headline)
                Spacer()
                Text("your own YouTube videos").font(.caption).foregroundStyle(.secondary)
            }

            if !m.missingTools.isEmpty { missingToolsBox }

            linksEditor

            HStack {
                Button("Paste", action: m.paste)
                if !m.linksText.isEmpty { Button("Clear") { m.linksText = "" } }
                Spacer()
                (count == 0 ? Text("no links") : Text("links: \(count)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .controlSize(.small)

            HStack {
                Picker("", selection: $m.mode) {
                    Text("MP3 (audio only)").tag("mp3")
                    Text("Video (mp4)").tag("video")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Picker("At once", selection: $m.parallel) {
                    ForEach(Model.parallelChoices, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .help("How many links download at the same time")
                Menu {
                    Toggle("Tidy titles and tags", isOn: $m.tidyTitles)
                    Toggle("Same loudness (MP3)", isOn: $m.sameLoudness)
                    Toggle("Skip what's already on the drive", isOn: $m.skipExisting)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Download options")
            }

            folderRow
            if let stage = m.cleaning { cleanBox(stage) }

            Button {
                m.download()
            } label: {
                (m.isRunning ? Text("Add to Queue (\(count))") : Text("Download (\(count))"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(count == 0 || !m.destAvailable || !m.missingTools.isEmpty || m.isCleaning)

            if !m.jobs.isEmpty {
                Divider()
                jobsSection
            }

            Divider()
            footer
        }
        .padding(12)
        .frame(width: 380)
        .onAppear { if !m.missingTools.isEmpty { m.checkTools() } }
    }

    private var missingToolsBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Not found: \(m.missingTools.joined(separator: ", "))", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("YTGrab needs yt-dlp and ffmpeg. Install them with Homebrew:")
                .font(.caption)
            HStack {
                Text(verbatim: "brew install yt-dlp ffmpeg")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                Spacer()
                Button("Copy", action: m.copyInstallCommand)
                Button("Check Again", action: m.checkTools)
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.12)))
    }

    private var linksEditor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $m.linksText)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(4)
            if m.linksText.isEmpty {
                Text("Paste links: one or a whole batch,\none per line (⌘V)")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 96)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3)))
    }

    private var folderRow: some View {
        HStack(spacing: 6) {
            Image(systemName: m.dest.hasPrefix("/Volumes/") ? "externaldrive" : "folder")
                .foregroundStyle(m.destAvailable ? Color.secondary : Color.red)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: Model.prettyPath(m.dest)).lineLimit(1).truncationMode(.middle)
                if !m.destAvailable {
                    Text("folder unavailable - is the drive plugged in?").font(.caption).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 4)
            Menu("Save To") {
                if !m.volumes.isEmpty {
                    Section("Drives") {
                        ForEach(m.volumes, id: \.self) { volume in
                            Button(volume.lastPathComponent) { m.dest = volume.path }
                        }
                    }
                }
                if !m.recent.isEmpty {
                    Section("Recent") {
                        ForEach(m.recent, id: \.self) { path in
                            Button(Model.prettyPath(path)) { m.dest = path }
                        }
                    }
                }
                Divider()
                Button("Choose Folder…") { m.chooseFolder() }
                Button("Open in Finder") { m.openFolder() }.disabled(!m.destAvailable)
                if let drive = m.cleanableDrive {
                    Divider()
                    Button("Clean “\(drive.name)”…") { m.scanDrive() }
                        .disabled(m.isRunning || m.isCleaning)
                }
            }
            .fixedSize()
        }
    }

    // MARK: Drive cleaning

    @ViewBuilder
    private func cleanBox(_ stage: CleanStage) -> some View {
        switch stage {
        case .scanning(let drive):
            busyRow(Text("Checking “\(drive)”…"))
        case .cleaning(let drive):
            busyRow(Text("Cleaning “\(drive)”…"))
        case let .scanned(drive, _, scan):
            box(icon: "externaldrive", color: .secondary) {
                Text(verbatim: drive).fontWeight(.semibold)
                Text("Tracks: \(scan.tracks)")
                if scan.junkCount == 0 {
                    Text("No macOS junk found.")
                } else {
                    Text("Junk: \(scan.junkCount) items, \(size(scan.junkBytes))")
                    Text(verbatim: "._*: \(scan.appleDouble.count)   .DS_Store: \(scan.dsStore.count)   .fseventsd: \(scan.hasFseventsd ? 1 : 0)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                problems(Text("Couldn't read:"), scan.problems)
                Toggle("Sort folders A-Z (car stereos play in write order)", isOn: $m.sortDrive)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                HStack {
                    Button("Clean") { m.cleanDrive(eject: false) }
                    Button("Clean and Eject") { m.cleanDrive(eject: true) }
                    Spacer()
                    Button("Cancel", action: m.closeCleaning)
                }
                .controlSize(.small)
                .padding(.top, 2)
                .disabled(m.isRunning)
            }
        case let .finished(drive, report, ejected):
            box(icon: report.succeeded ? "checkmark.seal.fill" : "exclamationmark.triangle.fill",
                color: report.succeeded ? .green : .orange, closable: true) {
                Text(verbatim: drive).fontWeight(.semibold)
                Text("Removed \(report.removed) of \(report.before.junkCount), freed \(size(report.freedBytes)).")
                if report.tracksKept {
                    Text("Tracks: \(report.before.tracks) before, \(report.after.tracks) after - none lost.")
                } else {
                    Text("Tracks: \(report.before.tracks) before, \(report.after.tracks) after - check the drive!")
                        .foregroundStyle(.red)
                }
                if report.leftovers.isEmpty { Text("No ._ files left.") }
                if let sorted = report.sorted {
                    if sorted.folders > 0 {
                        Text("Sorted A-Z: \(sorted.folders) folders.")
                    } else if sorted.failures.isEmpty {
                        Text("Folders were already in A-Z order.")
                    }
                    problems(Text("Not sorted:"), sorted.failures)
                }
                problems(Text("Still there:"), report.leftovers)
                problems(Text("Not deleted:"), report.otherFailures)
                switch ejected {
                case .done: Text("Ejected - you can unplug it.")
                case .failed(let reason): Text("Couldn't eject: \(reason)").foregroundStyle(.orange)
                case nil: EmptyView()
                }
            }
        case let .failed(drive, message):
            box(icon: "exclamationmark.triangle.fill", color: .orange, closable: true) {
                Text(verbatim: "\(drive): \(message)")
            }
        }
    }

    private func busyRow(_ text: Text) -> some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            text.font(.caption).foregroundStyle(.secondary)
        }
    }

    private func box<Content: View>(
        icon: String, color: Color, closable: Bool = false, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 3) { content() }
                .font(.caption)
            Spacer(minLength: 0)
            if closable {
                Button(action: m.closeCleaning) { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.1)))
    }

    /// Full path and error of each file, so nothing fails silently; the log has all of them.
    @ViewBuilder
    private func problems(_ title: Text, _ list: [DriveCleaner.Problem]) -> some View {
        if !list.isEmpty {
            title.foregroundStyle(.orange)
            ForEach(Array(list.prefix(5).enumerated()), id: \.offset) { _, problem in
                Text(verbatim: "\(problem.path)\n\(problem.reason)")
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if list.count > 5 {
                HStack {
                    Text("and \(list.count - 5) more - see the log")
                    Button("Log", action: m.openLog).controlSize(.small)
                }
            }
        }
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private var jobsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Group {
                    if !m.isRunning {
                        Text("Downloaded \(m.doneCount) of \(m.jobs.count)")
                    } else if m.isPaused {
                        Text("Paused, \(m.finishedCount) of \(m.jobs.count) done")
                    } else {
                        Text("\(m.finishedCount) of \(m.jobs.count) done")
                    }
                }
                .font(.subheadline.weight(.medium))
                Spacer()
                if m.isRunning {
                    Button(m.isPaused ? LocalizedStringKey("Resume") : LocalizedStringKey("Pause"), action: m.togglePause)
                    Button("Stop", action: m.stopAll)
                } else {
                    if m.failedCount > 0 {
                        Button("Retry (\(m.failedCount))", action: m.retryFailed)
                            .help("Download the failed links again")
                    }
                    Button("Clear List", action: m.clearJobs)
                }
            }
            .controlSize(.small)

            if m.jobs.count <= 5 {
                jobRows
            } else {
                ScrollView { jobRows }.frame(height: 230)
            }
        }
    }

    private var jobRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(m.jobs) { JobRow(job: $0) }
        }
    }

    private var footer: some View {
        HStack {
            Toggle("Launch at login", isOn: Binding(get: { m.launchAtLogin }, set: { m.setLaunchAtLogin($0) }))
                .toggleStyle(.checkbox)
            Spacer()
            Button("Log", action: m.openLog)
            Button("Quit", action: m.quit)
        }
        .controlSize(.small)
    }
}

struct JobRow: View {
    let job: Job
    @EnvironmentObject var m: Model

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            icon.frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: job.displayName).lineLimit(1).truncationMode(.middle)
                switch job.state {
                case .waiting:
                    Text("queued").font(.caption).foregroundStyle(.secondary)
                case .running:
                    ProgressView(value: job.progress).controlSize(.small)
                    if m.isPaused {
                        Text("paused").font(.caption).foregroundStyle(.secondary)
                    } else if job.itemCount > 0 {
                        Text(verbatim: "\(job.item)/\(job.itemCount) · \(job.phase)").font(.caption).foregroundStyle(.secondary)
                    } else if !job.phase.isEmpty {
                        Text(verbatim: job.phase).font(.caption).foregroundStyle(.secondary)
                    }
                case .done:
                    if let result = job.playlistResult {
                        Group {
                            if result.alreadyThere > 0 {
                                Text("\(result.downloaded) downloaded, \(result.alreadyThere) already on the drive")
                            } else {
                                Text("\(result.downloaded) downloaded")
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    } else if job.alreadyThere {
                        Text("already on the drive").font(.caption).foregroundStyle(.secondary)
                    }
                case .failed:
                    if let result = job.playlistResult, result.failed > 0 {
                        let total = result.downloaded + result.alreadyThere + result.failed
                        Text("\(result.failed) of \(total) failed").font(.caption).foregroundStyle(.red)
                    } else {
                        Text(verbatim: job.error ?? "").font(.caption).foregroundStyle(.red).lineLimit(2)
                    }
                }
            }
            Spacer(minLength: 0)
            if job.state == .done, let path = job.revealPath {
                Button { m.reveal(path) } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless)
                    .help("Show in Finder")
            }
            if job.state == .failed {
                Button { m.retry(job) } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .help("Download again")
            }
            if job.state == .waiting || job.state == .running {
                Button { m.cancel(job) } label: { Image(systemName: "xmark.circle") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Cancel this download")
            }
        }
    }

    @ViewBuilder private var icon: some View {
        switch job.state {
        case .waiting: Image(systemName: "clock").foregroundStyle(.secondary)
        case .running: Image(systemName: "arrow.down.circle").foregroundStyle(.blue)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }
}
