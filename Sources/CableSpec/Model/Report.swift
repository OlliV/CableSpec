import Foundation

/// Plain-text summary, used for "Copy Report" and `CableSpec --dump`.
enum Report {
    static func text(_ s: Snapshot) -> String {
        var lines: [String] = ["CableSpec report · \(s.machine)", ""]
        for p in s.ports {
            lines.append("■ \(p.title) — \(p.headline)")
            if let d = p.device { lines.append("  Device:  \(d.name) (\(d.subtitle))") }
            if let c = p.cable {
                lines.append("  Cable:   \(c.kind.label), \(Vendors.display(c.vendorID)) PID \(hex16(c.productID))")
                lines.append("           \(c.speed.map { "\($0.short) (\($0.standard))" } ?? "speed n/a") · "
                             + "\(c.amps.map { "\(Int($0)) A" } ?? "? A") · \(c.maxVolts) V · \(c.watts.map { "\($0) W" } ?? "? W")")
                lines.append("           length \(c.lengthText ?? "n/a") · \(c.certified ? "USB-IF XID \(c.xid)" : "not certified")")
                lines.append("           VDOs: " + c.vdos.map(hex32).joined(separator: " "))
            }
            if let l = p.dataLink { lines.append("  Link:    \(l.displayName) at \(l.rateText ?? "?")") }
            if let w = p.activePowerSource?.winning {
                lines.append(String(format: "  Power:   contract %@ · %.2f A (%.0f W)", w.voltageText, w.amps, w.watts))
            }
            if let src = p.activePowerSource, !src.options.isEmpty {
                lines.append("  Offers:  " + src.options.map { String(format: "%@ %.1fA", $0.voltageText, $0.amps) }.joined(separator: ", "))
            }
            if let pin = p.powerIn { lines.append(String(format: "  In:      %.1f W", Double(pin.milliwatts) / 1000)) }
            if let po = p.powerOut { lines.append(String(format: "  Out:     %.1f W", Double(po.milliwatts) / 1000)) }
            for i in p.insights { lines.append("  • \(i.title): \(i.detail)") }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
