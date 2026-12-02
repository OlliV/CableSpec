import SwiftUI

struct PortDetailView: View {
    let port: PortInfo

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                ConnectionHero(port: port)
                if port.isUSBC {
                    SpecGrid(port: port)
                }
                if port.state == .connected {
                    LiveSection(port: port)
                }
                if !port.insights.isEmpty {
                    InsightsSection(insights: port.insights)
                }
                if port.cable != nil || (port.partner?.hasIdentity ?? false) {
                    RawDataSection(port: port)
                }
                footnote
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(port.title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            statusPill
        }
    }

    private var subtitle: String {
        let supported = port.transportsSupported.filter { $0 != "CC" }.map { t -> String in
            switch t {
            case "CIO": return "Thunderbolt/USB4"
            case "USB3": return "USB 3"
            case "USB2": return "USB 2"
            default: return t
            }
        }
        return supported.isEmpty ? "Power port" : "Port supports " + supported.joined(separator: " · ")
    }

    private var statusPill: some View {
        switch port.state {
        case .empty: return Pill(text: "Empty", color: Theme.neutral, icon: "circle.dashed")
        case .cableOnly: return Pill(text: "Cable detected", color: Theme.power, icon: "cable.connector")
        case .connected: return Pill(text: "Connected", color: Theme.good, icon: "checkmark.circle.fill")
        }
    }

    private var footnote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
            Text("Cable specs come from the e-marker chip in the plug and are reported by the manufacturer, not measured. A damaged or counterfeit cable can claim more than it delivers. Cables without an e-marker can't report anything.")
        }
        .font(.system(size: 11))
        .foregroundStyle(.tertiary)
        .padding(.top, 4)
    }
}

// MARK: - Spec tiles

struct SpecTile: View {
    let icon: String
    let title: String
    let value: String
    var unit: String? = nil
    let detail: String
    let tint: Color
    var muted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(muted ? Color.secondary : tint)
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(muted ? AnyShapeStyle(.secondary) : AnyShapeStyle(LinearGradient(colors: [.white, tint.opacity(0.85)], startPoint: .top, endPoint: .bottom)))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if let unit {
                    Text(unit)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(CardBackground(tint: muted ? .white : tint, tintStrength: muted ? 0.02 : 0.13))
    }
}

struct SpecGrid: View {
    let port: PortInfo
    private let columns = [GridItem(.adaptive(minimum: 175, maximum: 260), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Cable capabilities", icon: "cable.connector.horizontal",
                          trailing: port.cable.map { c in AnyView(Text("\(Vendors.display(c.vendorID)) · PID \(hex16(c.productID))")
                              .font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary)) })
            LazyVGrid(columns: columns, spacing: 14) {
                if let c = port.cable {
                    cableTiles(c)
                } else {
                    unknownTiles
                }
            }
        }
    }

    @ViewBuilder private func cableTiles(_ c: CableInfo) -> some View {
        let tier = Theme.tier(c.speed)
        SpecTile(icon: "arrow.left.arrow.right", title: "Data",
                 value: c.speed?.value ?? "?", unit: c.speed?.unit,
                 detail: c.speed?.standard ?? "Speed not reported", tint: tier)
        SpecTile(icon: "bolt.fill", title: "Power",
                 value: c.watts.map(String.init) ?? "?", unit: "W",
                 detail: "\(c.amps.map { "\(Int($0)) A" } ?? "? A") · up to \(c.maxVolts) V" + (c.eprCapable ? " · EPR" : ""),
                 tint: Theme.power)
        SpecTile(icon: "display", title: "Video",
                 value: c.supportsVideo ? "Yes" : "No",
                 detail: c.videoDetail, tint: c.supportsVideo ? Theme.good : Theme.neutral, muted: !c.supportsVideo)
        SpecTile(icon: "bolt.horizontal.circle.fill", title: "Thunderbolt",
                 value: c.thunderboltValue ?? "No", unit: c.thunderboltValue == nil ? nil : "Gbps",
                 detail: c.thunderboltDetail, tint: Theme.tier(.gen3), muted: c.thunderboltValue == nil)
        SpecTile(icon: "ruler", title: "Length",
                 value: c.lengthText ?? "?",
                 detail: "Estimated from \(c.latencyText) signal delay", tint: Theme.info)
        SpecTile(icon: c.certified ? "checkmark.seal.fill" : "xmark.seal", title: "Certification",
                 value: c.certified ? "USB-IF" : "None",
                 detail: c.certified ? "XID \(c.xid)" : "Specs are self-reported",
                 tint: c.certified ? Theme.good : Theme.warn, muted: false)
    }

    @ViewBuilder private var unknownTiles: some View {
        switch port.state {
        case .empty:
            SpecTile(icon: "cable.connector", title: "Waiting", value: "—",
                     detail: "Connect a cable with a device or charger on the other end", tint: Theme.neutral, muted: true)
        case .cableOnly:
            SpecTile(icon: "cpu", title: "E-marker", value: "Found",
                     detail: "Connect the other end to read the specs", tint: Theme.power)
        case .connected:
            if port.eMarkerPending {
                SpecTile(icon: "hourglass", title: "E-marker", value: "…",
                         detail: "Reading the cable's chip", tint: Theme.power)
            } else {
                SpecTile(icon: "questionmark.circle", title: "E-marker", value: "None",
                         detail: "This cable doesn't report its specs", tint: Theme.neutral, muted: true)
                SpecTile(icon: "bolt.fill", title: "Power", value: "≤60", unit: "W",
                         detail: "3 A maximum without an e-marker", tint: Theme.power)
                if let l = port.dataLink, let g = l.gbps {
                    SpecTile(icon: "arrow.left.arrow.right", title: "Data (observed)",
                             value: g < 1 ? "480" : String(format: "%g", g), unit: g < 1 ? "Mbps" : "Gbps",
                             detail: "Measured from the live link", tint: Theme.accent(for: port))
                } else {
                    SpecTile(icon: "arrow.left.arrow.right", title: "Data", value: "?",
                             detail: "Unknown. Could be USB 2.0 only", tint: Theme.neutral, muted: true)
                }
            }
        }
    }
}

// MARK: - Live link & power

struct LiveSection: View {
    let port: PortInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Live connection", icon: "waveform.path.ecg")
            HStack(alignment: .top, spacing: 14) {
                if port.dataLink != nil || port.displayLink != nil || port.partner != nil {
                    dataCard.frame(maxWidth: .infinity)
                }
                if port.activePowerSource != nil || port.powerOut != nil || port.powerIn != nil {
                    powerCard.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Data link", systemImage: "arrow.left.arrow.right")
                .font(.system(size: 13, weight: .semibold))
            if let l = port.dataLink {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(l.rateText ?? "—").font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(l.displayName).foregroundStyle(.secondary).font(.system(size: 13))
                }
                SpeedComparison(link: l.gbps ?? 0, cable: port.cable?.speed, device: port.partner?.maxSpeed)
                if let p = l.product {
                    row("Device", [l.manufacturer, p].compactMap { $0 }.joined(separator: " "))
                }
            } else {
                Text("No data connection").foregroundStyle(.secondary).font(.system(size: 13))
            }
            if let d = port.displayLink {
                row("Display", d.rateText ?? "DisplayPort active")
            }
            if let partner = port.partner, partner.hasIdentity {
                row("Partner", "\(Vendors.display(partner.vendorID)) · \(partner.roleText ?? "PD device")")
                if !partner.ufpCapabilities.isEmpty { row("Device supports", partner.ufpCapabilities.joined(separator: ", ")) }
            }
            if let rev = port.partner?.pdRevision { row("USB PD", "Revision \(rev)") }
            row("Plug orientation", port.plugOrientation == 2 ? "Flipped (CC2)" : port.plugOrientation == 1 ? "Normal (CC1)" : "—")
            row("macOS cable flags", "Active: \(port.activeCableFlag ? "Yes" : "No") · Optical: \(port.opticalCableFlag ? "Yes" : "No")")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground(tint: Theme.accent(for: port), tintStrength: 0.08))
    }

    private var powerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Power", systemImage: "bolt.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.power)
            if let pin = port.powerIn {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.1f W", Double(pin.milliwatts) / 1000))
                        .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("into this Mac").foregroundStyle(.secondary).font(.system(size: 13))
                }
                row("Measured", String(format: "%.2f V × %.2f A", Double(pin.millivolts) / 1000, Double(pin.milliamps) / 1000))
                if let n = pin.adapterName { row("Adapter", n) }
            } else if let out = port.powerOut {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.1f W", Double(out.milliwatts) / 1000))
                        .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("to the device").foregroundStyle(.secondary).font(.system(size: 13))
                }
                row("Measured", String(format: "%.2f V × %.2f A", Double(out.millivolts) / 1000, Double(out.milliamps) / 1000))
                row("Port budget", String(format: "%.1f A", Double(out.configuredMilliamps) / 1000))
            }
            if let src = port.activePowerSource, !src.options.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Charger offers").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    PDOChart(options: src.options, winning: src.winning, cableAmps: port.cable?.amps ?? (port.noEMarker ? 3 : nil))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground(tint: Theme.power, tintStrength: 0.07))
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(v).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 12))
    }
}

/// Bars comparing the live link, the cable's rating and the device's maximum.
struct SpeedComparison: View {
    let link: Double
    let cable: USBSpeed?
    let device: USBSpeed?

    var body: some View {
        let maxG = max(link, cable?.gbps ?? 0, device?.gbps ?? 0, 10)
        VStack(spacing: 7) {
            bar("Link", link, maxG, Theme.good)
            if let cable { bar("Cable", cable.gbps, maxG, Theme.tier(cable)) }
            if let device { bar("Device", device.gbps, maxG, Theme.info) }
        }
    }

    private func bar(_ label: String, _ v: Double, _ maxG: Double, _ c: Color) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.06))
                    Capsule()
                        .fill(LinearGradient(colors: [c.opacity(0.6), c], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, g.size.width * CGFloat(log2(1 + v) / log2(1 + maxG))))
                        .shadow(color: c.opacity(0.5), radius: 4)
                }
            }
            .frame(height: 7)
            Text(v < 1 ? String(format: "%.0f Mbps", v * 1000) : String(format: "%g Gbps", v))
                .font(.system(size: 11, weight: .medium)).monospacedDigit()
                .frame(width: 64, alignment: .trailing)
        }
    }
}

/// Mini bar chart of the charger's power options, highlighting the negotiated one.
struct PDOChart: View {
    let options: [PowerOption]
    let winning: PowerOption?
    let cableAmps: Double?

    var body: some View {
        let maxW = options.map(\.watts).max() ?? 1
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(options) { o in
                let isWin = winning.map { $0.millivolts == o.millivolts && $0.milliamps == o.milliamps } ?? false
                let limited = cableAmps.map { o.amps > $0 + 0.01 } ?? false
                VStack(spacing: 5) {
                    Text("\(Int(o.watts.rounded()))W")
                        .font(.system(size: 10, weight: .bold)).monospacedDigit()
                        .foregroundStyle(isWin ? Theme.power : .secondary)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isWin ? AnyShapeStyle(LinearGradient(colors: [Theme.power, Theme.power.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                                    : AnyShapeStyle(Color.white.opacity(0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(limited ? Theme.warn : .clear,
                                                                                 style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                        .frame(height: max(10, 54 * CGFloat(o.watts / maxW)))
                        .shadow(color: isWin ? Theme.power.opacity(0.6) : .clear, radius: 6)
                    Text(o.voltageText).font(.system(size: 10)).foregroundStyle(.secondary)
                    Text(String(format: "%gA", o.amps)).font(.system(size: 9)).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .help(isWin ? "Negotiated" : limited ? "More current than this cable is rated for" : "Offered")
            }
        }
    }
}

// MARK: - Insights

struct InsightsSection: View {
    let insights: [Insight]
    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "What this means", icon: "lightbulb")
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                ForEach(insights) { i in
                    let c = Theme.tone(i.tone)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: i.icon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(c)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(c.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(i.title).font(.system(size: 13, weight: .semibold))
                            Text(i.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
                    .background(CardBackground(tint: c, tintStrength: 0.08, radius: 14))
                }
            }
        }
    }
}

// MARK: - Raw data

struct RawDataSection: View {
    let port: PortInfo
    private var expanded: Bool { PortStore.shared.rawExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { PortStore.shared.rawExpanded.toggle() }
            } label: {
                HStack {
                    SectionHeader(title: "Raw e-marker data", icon: "cpu")
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 16) {
                    if let c = port.cable {
                        vdoBlock(title: "Cable (SOP′)", subtitle: c.pdRevision.map { "PD revision \($0)" }, records: c.records())
                    }
                    if let p = port.partner, p.hasIdentity {
                        vdoBlock(title: "Device (SOP)", subtitle: p.pdRevision.map { "PD revision \($0)" }, records: p.records())
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private func vdoBlock(title: String, subtitle: String?, records: [VDORecord]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(.tertiary) }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(records.map { hex32($0.raw) }.joined(separator: " "), forType: .string)
                } label: { Label("Copy hex", systemImage: "doc.on.doc").font(.system(size: 11)) }
                .buttonStyle(.borderless)
            }
            ForEach(records) { r in
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("VDO \(r.index) · \(r.title)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Text(hex32(r.raw)).font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.power)
                            .textSelection(.enabled)
                    }
                    .frame(width: 190, alignment: .leading)
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 3) {
                        ForEach(r.fields, id: \.self) { f in
                            GridRow {
                                Text(f.name).foregroundStyle(.secondary)
                                Text(f.value)
                            }
                            .font(.system(size: 11.5))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
                if r.id != records.last?.id { Divider().opacity(0.4) }
            }
        }
        .padding(16)
        .background(CardBackground(tintStrength: 0.02, radius: 14))
    }
}
