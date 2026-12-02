import Foundation
import IOKit

/// Reads USB-C port, cable e-marker, partner and power information from the IORegistry.
/// Everything here is public, unprivileged data published by Apple's port drivers.
enum PortReader {

    static func read() -> Snapshot {
        let battery = batteryInfo()
        var ports: [PortInfo] = []

        for service in portServices() {
            defer { IOObjectRelease(service) }
            if var port = readPort(service) {
                if port.isChargingMac, let pin = battery.powerIn { port.powerIn = pin }
                if let out = battery.powerOut[port.number], port.isUSBC, out.milliwatts > 0 {
                    port.powerOut = out
                }
                ports.append(port)
            }
        }

        ports.sort { a, b in
            if a.isUSBC != b.isUSBC { return a.isUSBC }
            return a.number < b.number
        }
        return Snapshot(ports: ports, machine: machineModel(), takenAt: Date())
    }

    // MARK: - Port discovery

    private static func portServices() -> [io_object_t] {
        let match = IOServiceMatching("IOService") as NSMutableDictionary
        match["IOPropertyExistsMatch"] = "PortTypeDescription"
        var found = services(matching: match)
        if found.isEmpty {
            for cls in ["AppleTCControllerType10", "AppleTCControllerType11"] {
                found += services(matching: IOServiceMatching(cls))
            }
        }
        return found
    }

    private static func readPort(_ service: io_object_t) -> PortInfo? {
        let p = Registry.properties(service)
        guard let type = p["PortTypeDescription"] as? String,
              type == "USB-C" || type.hasPrefix("MagSafe") else { return nil }
        // Child transport nodes also carry "ParentPortType…"; skip anything that isn't the port itself.
        guard p["ParentPortType"] == nil else { return nil }

        let number = (p["PortNumber"] as? Int) ?? 0
        var cable: CableInfo?
        var partner: PartnerInfo?
        var partnerPresent = false
        var links: [LinkInfo] = []
        var sources: [PowerSource] = []

        for child in Registry.descendants(of: service) {
            defer { IOObjectRelease(child) }
            let cls = Registry.className(child)
            let cp = Registry.properties(child)
            let meta = cp["Metadata"] as? [String: Any] ?? [:]

            switch cls {
            case "IOPortTransportComponentCCUSBPDSOPp":
                cable = CableInfo(vdos: vdos(meta), pdRevision: cp["Specification Revision"] as? Int)
            case "IOPortTransportComponentCCUSBPDSOP":
                partnerPresent = true
                let v = vdos(meta)
                partner = PartnerInfo(vdos: v, pdRevision: cp["Specification Revision"] as? Int)
            case let c where c.hasPrefix("IOPortTransportState") && c != "IOPortTransportStateCC":
                let name = Registry.name(child)
                links.append(LinkInfo(
                    name: name,
                    active: (cp["Active"] as? Bool) ?? false,
                    generation: cp["GenerationDescription"] as? String,
                    rateText: (cp["DataRateDescription"] as? String).flatMap { $0 == "None" ? nil : $0 },
                    product: meta["Product"] as? String,
                    manufacturer: meta["Manufacturer"] as? String
                ))
            case "IOPortFeaturePowerSource":
                sources.append(powerSource(cp, name: Registry.name(child)))
            default:
                break
            }
        }

        let statusReg = p["Status Reg"] as? Data
        let connState = statusReg.flatMap { $0.first }.map { Int(($0 >> 1) & 0x7) }

        return PortInfo(
            id: (p["PortDescription"] as? String) ?? "\(type)@\(number)",
            number: number,
            kind: type,
            connected: (p["ConnectionActive"] as? Bool) ?? false,
            connState: connState,
            plugOrientation: (p["PlugOrientation"] as? Int) ?? 0,
            transportsSupported: (p["TransportsSupported"] as? [String]) ?? [],
            transportsActive: (p["TransportsActive"] as? [String]) ?? [],
            cable: cable,
            partner: partner,
            partnerPresent: partnerPresent,
            links: links.sorted { $0.name > $1.name },
            powerSources: sources.sorted { ($0.winning != nil ? 0 : 1) < ($1.winning != nil ? 0 : 1) },
            powerIn: nil,
            powerOut: nil,
            hpdAsserted: (p["HPDAsserted"] as? Bool) ?? false,
            dpPinAssignment: (p["DisplayPortPinAssignment"] as? Int) ?? 0,
            activeCableFlag: (p["ActiveCable"] as? Bool) ?? false,
            opticalCableFlag: (p["OpticalCable"] as? Bool) ?? false
        )
    }

    private static func vdos(_ meta: [String: Any]) -> [UInt32] {
        guard let list = meta["VDOs"] as? [Data] else { return [] }
        return list.map { d in
            let b = [UInt8](d)
            guard b.count >= 4 else { return 0 }
            return UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24
        }
    }

    private static func powerSource(_ p: [String: Any], name rawName: String) -> PowerSource {
        func option(_ d: [String: Any]) -> PowerOption {
            let cls = (d["Class"] as? String) ?? ""
            let kind = cls.replacingOccurrences(of: "IOPortFeaturePowerSourceOption", with: "")
            let maxV = (d["Voltage (mV)"] as? Int) ?? (d["Max Voltage (mV)"] as? Int) ?? 0
            let minV = d["Min Voltage (mV)"] as? Int
            let mA = (d["Max Current (mA)"] as? Int) ?? 0
            let mW = (d["Max Power (mW)"] as? Int) ?? (maxV * mA / 1000)
            return PowerOption(id: (d["UUID"] as? String) ?? "\(kind)\(maxV)\(mA)",
                               kind: kind.isEmpty ? "Fixed" : kind,
                               millivolts: maxV, minMillivolts: minV, milliamps: mA, milliwatts: mW)
        }
        // Published as an ordered set ("[…]" in ioreg), which may bridge as a set rather than an array.
        let rawOpts: [Any] = (p["PowerSourceOptions"] as? [Any])
            ?? (p["PowerSourceOptions"] as? NSOrderedSet)?.array
            ?? (p["PowerSourceOptions"] as? NSSet)?.allObjects
            ?? []
        let opts = rawOpts.compactMap { $0 as? [String: Any] }.map(option)
            .sorted { $0.millivolts < $1.millivolts }
        let win = (p["WinningPowerSourceOption"] as? [String: Any]).map(option)
        let name = (p["PowerSourceName"] as? String) ?? rawName.replacingOccurrences(of: " [*]", with: "")
        return PowerSource(name: name, active: rawName.contains("[*]"), options: opts, winning: win)
    }

    // MARK: - Battery / power telemetry

    private struct BatteryInfo {
        var powerIn: PowerIn?
        var powerOut: [Int: PowerOut] = [:]
    }

    private static func batteryInfo() -> BatteryInfo {
        var info = BatteryInfo()
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return info }
        defer { IOObjectRelease(svc) }
        let p = Registry.properties(svc)

        for d in (p["PowerOutDetails"] as? [[String: Any]]) ?? [] {
            guard let idx = d["PortIndex"] as? Int else { continue }
            info.powerOut[idx] = PowerOut(
                milliwatts: (d["Watts"] as? Int) ?? 0,
                millivolts: (d["ConfiguredVoltage"] as? Int) ?? 0,
                milliamps: (d["Current"] as? Int) ?? 0,
                configuredMilliamps: (d["ConfiguredCurrent"] as? Int) ?? 0
            )
        }

        if (p["ExternalConnected"] as? Bool) == true,
           let t = p["PowerTelemetryData"] as? [String: Any] {
            let adapter = p["AdapterDetails"] as? [String: Any]
            info.powerIn = PowerIn(
                milliwatts: (t["SystemPowerIn"] as? Int) ?? 0,
                millivolts: (t["SystemVoltageIn"] as? Int) ?? 0,
                milliamps: (t["SystemCurrentIn"] as? Int) ?? 0,
                adapterName: adapter?["Name"] as? String,
                adapterWatts: adapter?["Watts"] as? Int,
                charging: (p["IsCharging"] as? Bool) ?? false
            )
        }
        return info
    }

    private static func machineModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }

    private static func services(matching dict: NSDictionary) -> [io_object_t] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, dict as CFDictionary, &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var out: [io_object_t] = []
        while case let s = IOIteratorNext(it), s != 0 { out.append(s) }
        return out
    }
}

// MARK: - Thin IORegistry helpers

enum Registry {
    static func properties(_ e: io_registry_entry_t) -> [String: Any] {
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(e, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return [:] }
        return dict
    }

    static func className(_ e: io_object_t) -> String {
        var buf = [CChar](repeating: 0, count: 128)
        IOObjectGetClass(e, &buf)
        return String(cString: buf)
    }

    static func name(_ e: io_registry_entry_t) -> String {
        var buf = [CChar](repeating: 0, count: 128)
        IORegistryEntryGetName(e, &buf)
        return String(cString: buf)
    }

    static func descendants(of e: io_registry_entry_t) -> [io_object_t] {
        var it: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(e, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(it) }
        var out: [io_object_t] = []
        while case let c = IOIteratorNext(it), c != 0 { out.append(c) }
        return out
    }
}
