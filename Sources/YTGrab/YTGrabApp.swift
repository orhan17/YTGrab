import AppKit
import SwiftUI

@main
struct YTGrabApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = Model()

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(model)
        } label: {
            MenuLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuLabel: View {
    @ObservedObject var model: Model

    var body: some View {
        if model.isRunning {
            HStack(spacing: 3) {
                Image(systemName: model.isPaused ? "pause.circle.fill" : "arrow.down.circle.fill")
                Text(verbatim: "\(model.finishedCount)/\(model.jobs.count)")
            }
        } else {
            Image(systemName: "arrow.down.circle")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var demoWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--demo-window") {
            demoWindow = DemoWindow.show()
        }
    }
}

/// `--demo-window` shows the panel with sample downloads in a plain window, so
/// scripts/snapshot.sh can capture it for the README. It prints the window number.
enum DemoWindow {
    @MainActor static func show() -> NSWindow {
        let panel = PanelView()
            .environmentObject(Model.demo())
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        let host = NSHostingView(rootView: panel)
        host.frame.size = host.fittingSize
        let window = KeyWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.contentView = host
        window.center()
        // Controls in an inactive window turn grey, so the window has to be key for the picture.
        if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        window.makeKeyAndOrderFront(nil)
        print("window \(window.windowNumber)")
        fflush(stdout)
        return window
    }

    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }
}
