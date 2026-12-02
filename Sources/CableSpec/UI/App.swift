import SwiftUI
import AppKit

@Observable
@MainActor
final class PortStore {
    static let shared = PortStore()

    private(set) var snapshot: Snapshot = .empty
    // UI state lives here so the app builds without SwiftUI's @State macro
    // (the Command Line Tools don't ship the SwiftUI macro plugin).
    var selection: String?
    var copied = false
    var rawExpanded = false
    private(set) var lastRefresh: Date = .distantPast
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        let s = PortReader.read()
        lastRefresh = s.takenAt
        if s != snapshot { snapshot = s }
    }
}

struct CableSpecApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    private let store = PortStore.shared

    var body: some Scene {
        WindowGroup("CableSpec") {
            ContentView()
                .frame(minWidth: 980, minHeight: 700)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1180, height: 820)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Ports") {
                Button("Refresh") { store.refresh() }.keyboardShortcut("r")
                Button("Copy Report") { copyReport(store.snapshot) }.keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@MainActor
func copyReport(_ s: Snapshot) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(Report.text(s), forType: .string)
}
