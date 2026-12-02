import Foundation

struct Insight: Identifiable, Hashable {
    enum Tone { case good, info, warn }
    let tone: Tone
    let icon: String
    let title: String
    let detail: String
    var id: String { title }
}

/// What's on the far end of a port, for display.
struct DeviceSummary {
    let name: String
    let subtitle: String
    let symbol: String
}

extension PortInfo {

    var device: DeviceSummary? {
        guard state == .connected else { return nil }
        let link = dataLink
        let product = link?.product
        let maker = link?.manufacturer

        if let product {
            return DeviceSummary(name: product,
                                 subtitle: maker ?? partner.map { Vendors.display($0.vendorID) } ?? "USB device",
                                 symbol: Self.symbol(for: product))
        }
        if isChargingMac {
            let name = powerIn?.adapterName ?? "USB-C charger"
            let watts = activePowerSource?.options.map(\.watts).max().map { "\(Int($0.rounded())) W" }
            return DeviceSummary(name: name, subtitle: ["Power adapter", watts].compactMap { $0 }.joined(separator: " · "),
                                 symbol: "powerplug.fill")
        }
        if displayLink != nil || hpdAsserted {
            return DeviceSummary(name: "Display", subtitle: "DisplayPort Alt Mode", symbol: "display")
        }
        if let partner, partner.hasIdentity {
            return DeviceSummary(name: Vendors.display(partner.vendorID),
                                 subtitle: partner.roleText ?? "USB PD device",
                                 symbol: partner.isPowerBrick ? "powerplug.fill" : "cable.connector")
        }
        return DeviceSummary(name: "USB-C device", subtitle: partnerPresent ? "USB Power Delivery" : "Connected",
                             symbol: "cable.connector")
    }

    static func symbol(for product: String) -> String {
        let p = product.lowercased()
        if p.contains("iphone") { return "iphone" }
        if p.contains("ipad") { return "ipad" }
        if p.contains("ssd") || p.contains("drive") || p.contains("disk") || p.contains("storage") { return "externaldrive.fill" }
        if p.contains("hub") || p.contains("dock") { return "rectangle.connected.to.line.below" }
        if p.contains("display") || p.contains("monitor") { return "display" }
        if p.contains("keyboard") { return "keyboard" }
        if p.contains("mouse") { return "computermouse" }
        if p.contains("camera") { return "camera.fill" }
        if p.contains("audio") || p.contains("headphone") { return "headphones" }
        return "cable.connector"
    }

    var headline: String {
        switch state {
        case .empty: return "Nothing connected"
        case .cableOnly: return "Cable only · connect far end"
        case .connected:
            if let c = cable {
                return [c.speed?.short, c.watts.map { "\($0) W" }].compactMap { $0 }.joined(separator: " · ")
            }
            if eMarkerPending { return "Reading e-marker…" }
            if isUSBC { return "No e-marker · ≤60 W" }
            if let w = powerIn?.milliwatts { return String(format: "Charging · %.0f W", Double(w) / 1000) }
            return "Connected"
        }
    }

    var insights: [Insight] {
        var out: [Insight] = []

        if state == .cableOnly {
            out.append(.init(tone: .info, icon: "cable.connector.slash",
                             title: "Connect the other end",
                             detail: "An e-marked cable is plugged in, but nothing is on the far end. The Mac only queries the cable's chip once it is talking to a device or charger."))
            return out
        }
        guard state == .connected else { return out }

        let link = dataLink
        let linkGbps = link?.gbps

        if let c = cable {
            if c.certified {
                out.append(.init(tone: .good, icon: "checkmark.seal.fill", title: "USB-IF certified",
                                 detail: "This cable reports certification ID \(c.xid). Certified cables have passed USB-IF compliance testing."))
            } else {
                out.append(.init(tone: .warn, icon: "exclamationmark.triangle.fill", title: "Not certified",
                                 detail: "No USB-IF certification ID. Everything the cable reports is the maker's own claim and hasn't been independently tested."))
            }

            if let rated = c.speed, let lg = linkGbps, lg > 0.5 {
                if lg > rated.gbps + 0.01 {
                    out.append(.init(tone: .info, icon: "hare.fill", title: "Faster than rated",
                                     detail: "The link is running at \(link?.rateText ?? "") while the cable claims only \(rated.short). The e-marker under-reports. It works, but it isn't guaranteed."))
                } else if let dev = partner?.maxSpeed, dev > rated, abs(lg - rated.gbps) < 0.01 {
                    out.append(.init(tone: .warn, icon: "tortoise.fill", title: "Cable is the bottleneck",
                                     detail: "The device supports \(dev.short), but this cable is rated for \(rated.short). A faster cable would speed things up."))
                } else if abs(lg - rated.gbps) < 0.01 {
                    out.append(.init(tone: .info, icon: "gauge.with.dots.needle.100percent", title: "At the cable's limit",
                                     detail: "The link runs at the cable's full rated \(rated.short). If the device supports more, a faster cable would help."))
                }
            }

            // USB-C spec max lengths for passive cables: USB 2.0 ≈4 m, Gen1 ≈2 m, Gen2+ ≈1 m.
            if c.kind == .passive, let speed = c.speed, (1...8).contains(c.latencyCode) {
                let maxLen = speed == .usb2 ? 4 : speed == .gen1 ? 2 : 1
                if c.latencyCode > maxLen {
                    out.append(.init(tone: .warn, icon: "questionmark.diamond.fill", title: "Too long to be passive",
                                     detail: "The cable says it's passive but reports \(c.lengthText ?? "") of signal delay. A passive \(speed.short) cable can be at most ≈\(maxLen) m, so this is likely an active or optical cable with a generic e-marker."))
                }
            }

            if c.speed == .usb2 {
                out.append(.init(tone: .warn, icon: "xmark.circle.fill", title: "USB 2.0 only",
                                 detail: "This cable has no high-speed wires: 480 Mbps maximum and no video output."))
            }

            if let win = activePowerSource?.winning, let a = c.amps, Double(win.milliamps) > a * 1000 + 1 {
                out.append(.init(tone: .warn, icon: "bolt.trianglebadge.exclamationmark.fill", title: "Cable limits charging",
                                 detail: "The charger offers \(Int(win.watts)) W, but this cable is rated for \(Int(a)) A."))
            }
        } else if eMarkerPending {
            out.append(.init(tone: .info, icon: "hourglass", title: "Reading the e-marker",
                             detail: "The port detected an e-marker chip. Its specs will appear in a moment."))
        } else if isUSBC {
            out.append(.init(tone: .info, icon: "questionmark.circle.fill", title: "No e-marker",
                             detail: "This cable didn't identify itself. Cables without an e-marker are limited to 3 A (60 W), and their data speed can't be read. It may be USB 2.0 only."))
            if let lg = linkGbps, lg >= 5 {
                out.append(.init(tone: .good, icon: "checkmark.circle.fill", title: "High-speed wires present",
                                 detail: "A \(link?.rateText ?? "") link is running, so this cable carries the SuperSpeed pairs."))
            }
        }

        if let pin = powerIn {
            let w = Double(pin.milliwatts) / 1000
            out.append(.init(tone: .good, icon: "bolt.fill", title: String(format: "Charging this Mac · %.1f W", w),
                             detail: String(format: "%.2f V × %.2f A coming in", Double(pin.millivolts) / 1000, Double(pin.milliamps) / 1000)
                                 + (pin.adapterWatts.map { " from a \($0) W-rated adapter." } ?? ".")))
        }
        if let out_ = powerOut {
            out.append(.init(tone: .info, icon: "bolt.horizontal.fill",
                             title: String(format: "Powering the device · %.1f W", Double(out_.milliwatts) / 1000),
                             detail: String(format: "The Mac is supplying %.1f V at %.2f A (budget %.1f A).",
                                            Double(out_.millivolts) / 1000, Double(out_.milliamps) / 1000,
                                            Double(out_.configuredMilliamps) / 1000)))
        }
        return out
    }
}
