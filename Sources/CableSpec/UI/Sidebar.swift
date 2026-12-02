import SwiftUI

struct Sidebar: View {
    let ports: [PortInfo]
    let machine: String
    @Binding var selection: String?

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(ports) { port in
                    PortRow(port: port).tag(port.id)
                }
            } header: {
                Text("Ports")
            } footer: {
                if !machine.isEmpty {
                    Text(machine)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 6)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top) {
            HStack(spacing: 10) {
                AppGlyph(size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("CableSpec").font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("USB-C cable inspector").font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }
}

struct PortRow: View {
    let port: PortInfo

    var body: some View {
        let accent = Theme.accent(for: port)
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accent.opacity(port.state == .empty ? 0.08 : 0.2))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(port.state == .empty ? Color.secondary : accent)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(port.title).font(.system(size: 13, weight: .semibold))
                Text(port.headline)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if port.state != .empty {
                Circle().fill(accent).frame(width: 7, height: 7).shadow(color: accent, radius: 3)
            }
        }
        .padding(.vertical, 4)
        .opacity(port.state == .empty ? 0.65 : 1)
    }

    private var icon: String {
        switch port.state {
        case .empty: return port.isUSBC ? "circle.dashed" : "bolt.slash"
        case .cableOnly: return "cable.connector"
        case .connected:
            if !port.isUSBC || (port.isChargingMac && port.dataLink == nil) { return "bolt.fill" }
            return port.device?.symbol ?? "cable.connector"
        }
    }
}

/// Small rendition of the app icon, also used by the icon renderer.
struct AppGlyph: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.12, blue: 0.36), Color(red: 0.03, green: 0.05, blue: 0.12)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            // USB-C receptacle
            Capsule()
                .strokeBorder(LinearGradient(colors: [Theme.tier(.gen1), Theme.tier(.gen3), Theme.tier(.gen4)],
                                             startPoint: .leading, endPoint: .trailing),
                              lineWidth: size * 0.075)
                .frame(width: size * 0.62, height: size * 0.27)
                .shadow(color: Theme.tier(.gen3).opacity(0.8), radius: size * 0.06)
            Capsule()
                .fill(Color.white.opacity(0.85))
                .frame(width: size * 0.34, height: size * 0.055)
        }
        .frame(width: size, height: size)
    }
}
