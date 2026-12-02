import SwiftUI

struct ContentView: View {
    private var store: PortStore { PortStore.shared }
    private var selection: String? {
        get { store.selection }
        nonmutating set { store.selection = newValue }
    }
    private var copied: Bool {
        get { store.copied }
        nonmutating set { store.copied = newValue }
    }
    private var selectionBinding: Binding<String?> {
        Binding(get: { PortStore.shared.selection }, set: { PortStore.shared.selection = $0 })
    }

    private var ports: [PortInfo] { store.snapshot.ports }
    private var selected: PortInfo? { ports.first { $0.id == selection } }

    var body: some View {
        NavigationSplitView {
            Sidebar(ports: ports, machine: store.snapshot.machine, selection: selectionBinding)
                .navigationSplitViewColumnWidth(min: 250, ideal: 270, max: 320)
        } detail: {
            ZStack {
                Backdrop(accent: selected.map(Theme.accent(for:)) ?? Theme.neutral)
                if let port = selected {
                    PortDetailView(port: port)
                        .id(port.id)
                        .transition(.opacity)
                } else {
                    ContentUnavailableView("No USB-C ports found", systemImage: "cable.connector",
                                           description: Text("CableSpec reads Apple's USB-C port drivers."))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: selection)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                LiveBadge()
                Button {
                    copyReport(store.snapshot)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy Report", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .help("Copy a text report of all ports")
            }
        }
        .onAppear(perform: pickDefault)
        .onChange(of: ports.map(\.id)) { pickDefault() }
    }

    private func pickDefault() {
        if selection == nil || !ports.contains(where: { $0.id == selection }) {
            selection = (ports.first { $0.cable != nil } ?? ports.first { $0.state == .connected } ?? ports.first)?.id
        }
    }
}

/// Dark gradient with a soft glow tinted by the selected port's speed tier.
struct Backdrop: View {
    let accent: Color
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [accent.opacity(0.22), .clear], center: .init(x: 0.5, y: 0.08),
                           startRadius: 10, endRadius: 520)
                .animation(.easeInOut(duration: 0.6), value: accent)
        }
        .ignoresSafeArea()
    }
}

struct LiveBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { tl in
                let pulse = (sin(tl.date.timeIntervalSinceReferenceDate * 2.8) + 1) / 2
                Circle()
                    .fill(Theme.good)
                    .frame(width: 7, height: 7)
                    .shadow(color: Theme.good, radius: 1 + 4 * pulse)
                    .opacity(0.55 + 0.45 * pulse)
            }
            .frame(width: 12, height: 12)
            Text("Live").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .help("Updates automatically as you plug and unplug")
    }
}
