import Foundation

/// An active (or idle) transport on a port: USB2, USB3, CIO (Thunderbolt/USB4), DisplayPort.
struct LinkInfo: Equatable, Identifiable {
    let name: String
    let active: Bool
    let generation: String?
    let rateText: String?
    let product: String?
    let manufacturer: String?
    var id: String { name }

    /// Parsed data rate in Gbps ("10 Gbps" → 10, "480 Mbps" → 0.48).
    var gbps: Double? {
        guard let t = rateText else { return nil }
        let parts = t.split(separator: " ")
        guard let n = parts.first.flatMap({ Double($0) }) else { return nil }
        if t.localizedCaseInsensitiveContains("mbps") { return n / 1000 }
        if t.localizedCaseInsensitiveContains("gbps") { return n }
        return nil
    }

    var displayName: String {
        switch name {
        case "CIO": return "Thunderbolt / USB4"
        case "USB3": return "USB 3"
        case "USB2": return "USB 2"
        case "DisplayPort": return "DisplayPort"
        default: return name
        }
    }
}

struct PowerOption: Equatable, Identifiable {
    let id: String
    let kind: String        // Fixed, PPS, AVS…
    let millivolts: Int     // fixed voltage, or max for programmable
    let minMillivolts: Int? // for programmable supplies
    let milliamps: Int
    let milliwatts: Int

    var watts: Double { Double(milliwatts) / 1000 }
    var volts: Double { Double(millivolts) / 1000 }
    var amps: Double { Double(milliamps) / 1000 }

    var voltageText: String {
        if let mn = minMillivolts {
            return String(format: "%g–%g V", Double(mn) / 1000, volts)
        }
        return String(format: "%g V", volts)
    }
}

struct PowerSource: Equatable, Identifiable {
    let name: String        // USB-PD, TypeC, Brick ID
    let active: Bool
    let options: [PowerOption]
    let winning: PowerOption?
    var id: String { name }
}

/// Live power the Mac is sending out of a port.
struct PowerOut: Equatable {
    let milliwatts: Int
    let millivolts: Int
    let milliamps: Int
    let configuredMilliamps: Int
}

/// Live power coming into the Mac (from AppleSmartBattery telemetry).
struct PowerIn: Equatable {
    let milliwatts: Int
    let millivolts: Int
    let milliamps: Int
    let adapterName: String?
    let adapterWatts: Int?
    let charging: Bool
}

struct PortInfo: Equatable, Identifiable {
    let id: String
    let number: Int
    let kind: String              // "USB-C", "MagSafe 3"
    let connected: Bool
    let connState: Int?           // from controller status register (best effort)
    let plugOrientation: Int
    let transportsSupported: [String]
    let transportsActive: [String]
    let cable: CableInfo?
    let partner: PartnerInfo?
    let partnerPresent: Bool      // a PD partner (SOP) node exists
    let links: [LinkInfo]
    let powerSources: [PowerSource]
    var powerIn: PowerIn?
    var powerOut: PowerOut?
    let hpdAsserted: Bool
    let dpPinAssignment: Int
    let activeCableFlag: Bool
    let opticalCableFlag: Bool

    var title: String { kind == "USB-C" ? "USB-C Port \(number)" : kind }
    var isUSBC: Bool { kind == "USB-C" }

    /// Best non-USB2 link that's active (falls back to USB2).
    var dataLink: LinkInfo? {
        let active = links.filter { $0.active && $0.name != "DisplayPort" }
        return active.max { ($0.gbps ?? 0) < ($1.gbps ?? 0) }
    }
    var displayLink: LinkInfo? { links.first { $0.name == "DisplayPort" && $0.active } }
    var activePowerSource: PowerSource? {
        powerSources.first { $0.winning != nil } ?? powerSources.first { $0.active }
    }
    var isChargingMac: Bool { activePowerSource?.winning != nil }

    /// e-marked cable detected but nothing on the far end (controller reports Ra only).
    var cableOnly: Bool { connected && connState == 4 && !partnerPresent && dataLink == nil }
    /// Controller reports Ra (e-marker present) but the identity hasn't been read yet.
    var eMarkerPending: Bool { connected && cable == nil && connState == 7 }
    /// Connected through a cable that didn't identify itself, so no e-marker.
    var noEMarker: Bool { isUSBC && connected && cable == nil && !cableOnly && !eMarkerPending }

    enum State { case empty, cableOnly, connected }
    var state: State {
        if !connected { return .empty }
        if cableOnly { return .cableOnly }
        return .connected
    }
}

struct Snapshot: Equatable {
    var ports: [PortInfo]
    var machine: String
    var takenAt: Date

    static let empty = Snapshot(ports: [], machine: "", takenAt: .distantPast)

    static func == (a: Snapshot, b: Snapshot) -> Bool {
        a.ports == b.ports && a.machine == b.machine
    }
}
