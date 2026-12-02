import Foundation

// MARK: - Bit helpers

@inline(__always)
func bits(_ v: UInt32, _ hi: Int, _ lo: Int) -> Int {
    let width = UInt32(hi - lo + 1)
    return Int((v >> UInt32(lo)) & ((1 << width) - 1))
}

func hex32(_ v: UInt32) -> String { String(format: "0x%08X", v) }
func hex16(_ v: Int) -> String { String(format: "0x%04X", v) }

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

// MARK: - USB speed

enum USBSpeed: Int, Comparable, CaseIterable {
    case usb2 = 0, gen1, gen2, gen3, gen4

    static func < (a: USBSpeed, b: USBSpeed) -> Bool { a.rawValue < b.rawValue }

    var gbps: Double { [0.48, 5, 10, 40, 80][rawValue] }
    var value: String { ["480", "5", "10", "40", "80"][rawValue] }
    var unit: String { rawValue == 0 ? "Mbps" : "Gbps" }
    var short: String { "\(value) \(unit)" }
    var standard: String {
        ["USB 2.0", "USB 3.2 Gen 1", "USB 3.2 Gen 2", "USB4 Gen 3", "USB4 Gen 4"][rawValue]
    }
}

/// One decoded bit field of a VDO, for the raw-data view.
struct DecodedField: Hashable {
    let name: String
    let value: String
}

/// One 32-bit Vendor Data Object with its decoded fields.
struct VDORecord: Hashable, Identifiable {
    let index: Int
    let title: String
    let raw: UInt32
    let fields: [DecodedField]
    var id: Int { index }
}

// MARK: - ID Header (shared by cable and partner)

struct IDHeader: Equatable {
    let raw: UInt32
    var usbHost: Bool { bits(raw, 31, 31) == 1 }
    var usbDevice: Bool { bits(raw, 30, 30) == 1 }
    /// SOP: UFP product type. SOP': cable plug / VPD product type.
    var productType: Int { bits(raw, 29, 27) }
    var modal: Bool { bits(raw, 26, 26) == 1 }
    var dfpType: Int { bits(raw, 25, 23) }
    var connectorType: Int { bits(raw, 22, 21) }
    var vendorID: Int { bits(raw, 15, 0) }

    var connectorText: String {
        switch connectorType {
        case 2: return "USB-C receptacle"
        case 3: return "USB-C plug"
        default: return "Not specified"
        }
    }

    func fields(isCable: Bool) -> [DecodedField] {
        var f: [DecodedField] = [
            .init(name: "Vendor ID", value: hex16(vendorID) + (Vendors.name(for: vendorID).map { " (\($0))" } ?? "")),
        ]
        if isCable {
            f.append(.init(name: "Product type", value: CableInfo.kindName(productType)))
        } else {
            f.append(.init(name: "USB host capable", value: usbHost ? "Yes" : "No"))
            f.append(.init(name: "USB device capable", value: usbDevice ? "Yes" : "No"))
            f.append(.init(name: "UFP product type", value: PartnerInfo.ufpName(productType) ?? "—"))
            f.append(.init(name: "DFP product type", value: PartnerInfo.dfpName(dfpType) ?? "—"))
            f.append(.init(name: "Connector", value: connectorText))
        }
        f.append(.init(name: "Modal operation", value: modal ? "Supported" : "No"))
        return f
    }
}

// MARK: - Cable (SOP')

struct CableInfo: Equatable {
    enum Kind: Equatable {
        case passive, active, vpd, other(Int)
        var label: String {
            switch self {
            case .passive: return "Passive cable"
            case .active: return "Active cable"
            case .vpd: return "VCONN-powered device"
            case .other(let n): return "Cable plug type \(n)"
            }
        }
    }

    static func kindName(_ code: Int) -> String {
        switch code {
        case 3: return "Passive cable"
        case 4: return "Active cable"
        case 6: return "VCONN-powered device"
        default: return "Unknown (\(code))"
        }
    }

    let vdos: [UInt32]
    let pdRevision: Int?

    var header: IDHeader { IDHeader(raw: vdos[safe: 0] ?? 0) }
    var vendorID: Int { header.vendorID }
    var kind: Kind {
        switch header.productType {
        case 3: return .passive
        case 4: return .active
        case 6: return .vpd
        default: return .other(header.productType)
        }
    }
    var xid: UInt32 { vdos[safe: 1] ?? 0 }
    var certified: Bool { xid != 0 }
    var productID: Int { vdos[safe: 2].map { bits($0, 31, 16) } ?? 0 }
    var bcdDevice: Int { vdos[safe: 2].map { bits($0, 15, 0) } ?? 0 }
    var vdo1: UInt32? { vdos[safe: 3] }
    var vdo2: UInt32? { kind == .active ? vdos[safe: 4] : nil }

    private func f(_ hi: Int, _ lo: Int) -> Int { vdo1.map { bits($0, hi, lo) } ?? 0 }

    var speed: USBSpeed? { vdo1 == nil ? nil : USBSpeed(rawValue: f(2, 0)) }
    var amps: Double? {
        switch f(6, 5) {
        case 1: return 3
        case 2: return 5
        default: return nil
        }
    }
    var maxVolts: Int { [20, 30, 40, 50][f(10, 9)] }
    var eprCapable: Bool { f(17, 17) == 1 }
    var watts: Int? {
        guard let a = amps else { return nil }
        if a >= 5 && eprCapable && maxVolts >= 50 { return 240 }
        return Int(a * 20)
    }
    var hwVersion: Int { f(31, 28) }
    var fwVersion: Int { f(27, 24) }
    var vdoVersion: Int { f(23, 21) }
    var plugText: String {
        switch f(19, 18) {
        case 2: return "USB-C"
        case 3: return "Captive"
        default: return "Reserved"
        }
    }
    var latencyCode: Int { f(16, 13) }
    var lengthText: String? {
        switch latencyCode {
        case 1...7: return "≈\(latencyCode) m"
        case 8: return ">7 m"
        case 9: return "≈200 m"
        case 10: return "≈400 m"
        case 11: return "≈600 m"
        default: return nil
        }
    }
    var latencyText: String {
        switch latencyCode {
        case 1: return "<10 ns"
        case 2...7: return "\((latencyCode - 1) * 10)–\(latencyCode * 10) ns"
        case 8: return ">70 ns"
        case 9: return "1000 ns"
        case 10: return "2000 ns"
        case 11: return "3000 ns"
        default: return "Unknown"
        }
    }
    var terminationText: String {
        switch (kind, f(12, 11)) {
        case (.passive, 0): return "VCONN not required"
        case (.passive, 1): return "VCONN required"
        case (.active, 2): return "One end active"
        case (.active, 3): return "Both ends active"
        default: return "Code \(f(12, 11))"
        }
    }

    // Active-cable extras
    var hasSOPDoublePrime: Bool { kind == .active && f(3, 3) == 1 }
    var vbusThroughCable: Bool { kind == .active ? f(4, 4) == 1 : true }
    var optical: Bool { vdo2.map { bits($0, 10, 10) == 1 } ?? false }
    var retimer: Bool? { vdo2.map { bits($0, 9, 9) == 1 } }
    var usb4Supported: Bool? { vdo2.map { bits($0, 8, 8) == 0 } }

    // Derived capabilities
    var supportsVideo: Bool { (speed ?? .usb2) >= .gen1 }
    var videoDetail: String {
        switch speed ?? .usb2 {
        case .usb2: return "No high-speed wires"
        case .gen1: return "DisplayPort Alt Mode · HBR2-class"
        case .gen2: return "DisplayPort Alt Mode · HBR3-class"
        case .gen3: return "DisplayPort · UHBR10-class"
        case .gen4: return "DisplayPort · UHBR20-class"
        }
    }
    var thunderboltValue: String? {
        switch speed ?? .usb2 {
        case .gen4: return "80"
        case .gen3: return "40"
        case .gen2: return "20"
        default: return nil
        }
    }
    var thunderboltDetail: String {
        switch speed ?? .usb2 {
        case .gen4: return "Thunderbolt 5 / USB4 v2"
        case .gen3: return "Thunderbolt 3 / 4 · USB4"
        case .gen2: return "Thunderbolt 3 at half speed"
        default: return "Not rated for Thunderbolt"
        }
    }

    func records() -> [VDORecord] {
        var r: [VDORecord] = []
        if let h = vdos[safe: 0] {
            r.append(.init(index: 0, title: "ID Header", raw: h, fields: IDHeader(raw: h).fields(isCable: true)))
        }
        if let c = vdos[safe: 1] {
            r.append(.init(index: 1, title: "Cert Stat", raw: c, fields: [
                .init(name: "USB-IF XID", value: c == 0 ? "None (not certified)" : "\(c)"),
            ]))
        }
        if let p = vdos[safe: 2] {
            r.append(.init(index: 2, title: "Product", raw: p, fields: [
                .init(name: "Product ID", value: hex16(bits(p, 31, 16))),
                .init(name: "bcdDevice", value: hex16(bits(p, 15, 0))),
            ]))
        }
        if let v = vdo1 {
            var fields: [DecodedField] = [
                .init(name: "HW / FW version", value: "\(hwVersion) / \(fwVersion)"),
                .init(name: "VDO version", value: "1.\(vdoVersion)"),
                .init(name: "Plug", value: plugText),
                .init(name: "EPR capable", value: eprCapable ? "Yes" : "No"),
                .init(name: "Latency", value: latencyText + (lengthText.map { " (\($0))" } ?? "")),
                .init(name: "Termination", value: terminationText),
                .init(name: "Max VBUS voltage", value: "\(maxVolts) V"),
                .init(name: "VBUS current", value: amps.map { "\(Int($0)) A" } ?? "Reserved"),
                .init(name: "Highest USB speed", value: speed.map { "\($0.standard) (\($0.short))" } ?? "Reserved"),
            ]
            if kind == .active {
                fields.append(.init(name: "VBUS through cable", value: vbusThroughCable ? "Yes" : "No"))
                fields.append(.init(name: "SOP'' controller", value: hasSOPDoublePrime ? "Present" : "No"))
            }
            r.append(.init(index: 3, title: kind == .active ? "Active Cable VDO 1" : "Passive Cable VDO", raw: v, fields: fields))
        }
        if let v2 = vdo2 {
            r.append(.init(index: 4, title: "Active Cable VDO 2", raw: v2, fields: [
                .init(name: "Max operating temp", value: "\(bits(v2, 31, 24)) °C"),
                .init(name: "Shutdown temp", value: "\(bits(v2, 23, 16)) °C"),
                .init(name: "Physical connection", value: bits(v2, 10, 10) == 1 ? "Optical" : "Copper"),
                .init(name: "Active element", value: bits(v2, 9, 9) == 1 ? "Re-timer" : "Re-driver"),
                .init(name: "USB4", value: bits(v2, 8, 8) == 0 ? "Supported" : "Not supported"),
                .init(name: "USB 3.2", value: bits(v2, 4, 4) == 0 ? "Supported" : "Not supported"),
                .init(name: "USB 2.0", value: bits(v2, 5, 5) == 0 ? "Supported" : "Not supported"),
                .init(name: "Lanes", value: bits(v2, 3, 3) == 1 ? "Two" : "One"),
            ]))
        }
        return r
    }
}

// MARK: - Port partner (SOP)

struct PartnerInfo: Equatable {
    let vdos: [UInt32]
    let pdRevision: Int?

    static func ufpName(_ c: Int) -> String? {
        switch c {
        case 1: return "PDUSB hub"
        case 2: return "PDUSB peripheral"
        case 3: return "Power sink device"
        case 5: return "Alternate Mode adapter"
        default: return nil
        }
    }
    static func dfpName(_ c: Int) -> String? {
        switch c {
        case 1: return "PDUSB hub"
        case 2: return "PDUSB host"
        case 3: return "Power brick"
        default: return nil
        }
    }

    var header: IDHeader { IDHeader(raw: vdos[safe: 0] ?? 0) }
    var vendorID: Int { header.vendorID }
    var xid: UInt32 { vdos[safe: 1] ?? 0 }
    var productID: Int { vdos[safe: 2].map { bits($0, 31, 16) } ?? 0 }
    var hasIdentity: Bool { !vdos.isEmpty }

    private var hasUFP: Bool { [1, 2].contains(header.productType) }
    private var hasDFP: Bool { (1...3).contains(header.dfpType) }
    var ufpVDO: UInt32? { hasUFP ? vdos[safe: 3] : nil }
    var dfpVDO: UInt32? { hasDFP ? vdos[safe: hasUFP ? 5 : 3] : nil }

    var maxSpeed: USBSpeed? { ufpVDO.flatMap { USBSpeed(rawValue: bits($0, 2, 0)) } }
    var ufpCapabilities: [String] {
        guard let u = ufpVDO else { return [] }
        let names = ["USB 2.0", "Billboard", "USB 3.2", "USB4"]
        return (0..<4).filter { bits(u, 24 + $0, 24 + $0) == 1 }.map { names[$0] }
    }
    var dfpCapabilities: [String] {
        guard let d = dfpVDO else { return [] }
        let names = ["USB 2.0", "USB 3.2", "USB4"]
        return (0..<3).filter { bits(d, 24 + $0, 24 + $0) == 1 }.map { names[$0] }
    }
    var roleText: String? {
        PartnerInfo.ufpName(header.productType) ?? PartnerInfo.dfpName(header.dfpType)
    }
    var isPowerBrick: Bool { header.dfpType == 3 }

    func records() -> [VDORecord] {
        var r: [VDORecord] = []
        if let h = vdos[safe: 0] {
            r.append(.init(index: 0, title: "ID Header", raw: h, fields: IDHeader(raw: h).fields(isCable: false)))
        }
        if let c = vdos[safe: 1] {
            r.append(.init(index: 1, title: "Cert Stat", raw: c, fields: [
                .init(name: "USB-IF XID", value: c == 0 ? "None" : "\(c)"),
            ]))
        }
        if let p = vdos[safe: 2] {
            r.append(.init(index: 2, title: "Product", raw: p, fields: [
                .init(name: "Product ID", value: hex16(bits(p, 31, 16))),
                .init(name: "bcdDevice", value: hex16(bits(p, 15, 0))),
            ]))
        }
        if let u = ufpVDO {
            var alt: [String] = []
            if bits(u, 3, 3) == 1 { alt.append("TBT3") }
            if bits(u, 4, 4) == 1 { alt.append("reconfiguring") }
            if bits(u, 5, 5) == 1 { alt.append("non-reconfiguring") }
            r.append(.init(index: 3, title: "UFP VDO", raw: u, fields: [
                .init(name: "VDO version", value: "1.\(bits(u, 31, 29))"),
                .init(name: "Device capability", value: ufpCapabilities.joined(separator: ", ").ifEmpty("—")),
                .init(name: "Alternate modes", value: alt.joined(separator: ", ").ifEmpty("None")),
                .init(name: "Highest USB speed", value: maxSpeed.map { "\($0.standard) (\($0.short))" } ?? "Reserved"),
            ]))
        }
        if let d = dfpVDO {
            let idx = vdos.firstIndex(of: d) ?? 3
            r.append(.init(index: idx, title: "DFP VDO", raw: d, fields: [
                .init(name: "VDO version", value: "1.\(bits(d, 31, 29))"),
                .init(name: "Host capability", value: dfpCapabilities.joined(separator: ", ").ifEmpty("—")),
                .init(name: "Port number", value: "\(bits(d, 4, 0))"),
            ]))
        }
        // Any remaining (pad / unknown) VDOs
        let shown = Set(r.map(\.index))
        for (i, v) in vdos.enumerated() where !shown.contains(i) {
            r.append(.init(index: i, title: v == 0 ? "Pad" : "VDO \(i)", raw: v, fields: []))
        }
        return r.sorted { $0.index < $1.index }
    }
}

extension String {
    func ifEmpty(_ s: String) -> String { isEmpty ? s : self }
}
