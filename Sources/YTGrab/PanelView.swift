import SwiftUI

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
            }

            folderRow
            if m.isCleaning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Cleaning the drive…").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let result = m.cleanResult { cleanBanner(result) }

            Button {
                m.download()
            } label: {
                (m.isRunning ? Text("Add to Queue (\(count))") : Text("Download (\(count))"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(count == 0 || !m.destAvailable || !m.missingTools.isEmpty)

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
                if let drive = m.destDrive {
                    Divider()
                    Group {
                        Button("Clean “\(drive)”") { m.cleanDrive(eject: false) }
                        Button("Clean and Eject “\(drive)”") { m.cleanDrive(eject: true) }
                    }
                    .disabled(!m.destAvailable || m.isRunning || m.isCleaning)
                }
            }
            .fixedSize()
        }
    }

    private func cleanBanner(_ result: CleanResult) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: result.error == nil ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(result.error == nil ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                if let error = result.error {
                    Text(verbatim: "\(result.drive): \(error)")
                } else {
                    let freed = ByteCountFormatter.string(fromByteCount: Int64(result.freedKB) * 1024, countStyle: .file)
                    Text("\(result.drive): removed \(result.files) junk files, freed \(freed).")
                    Text("Tracks: \(result.tracksAfter), none lost.").foregroundStyle(.secondary)
                    if result.ejected {
                        Text("Ejected - you can unplug it.").foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption)
            Spacer(minLength: 0)
            Button { m.cleanResult = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .controlSize(.small)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.1)))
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
                    } else if !job.phase.isEmpty {
                        Text(verbatim: job.phase).font(.caption).foregroundStyle(.secondary)
                    }
                case .done:
                    EmptyView()
                case .failed:
                    Text(verbatim: job.error ?? "").font(.caption).foregroundStyle(.red).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if job.state == .done, let file = job.file {
                Button { m.reveal(file) } label: { Image(systemName: "magnifyingglass") }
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
