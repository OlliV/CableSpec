import Foundation

/// A small table of well-known USB vendor IDs. Unknown IDs are shown as hex.
enum Vendors {
    static let table: [Int: String] = [
        0x03F0: "HP",
        0x0451: "Texas Instruments",
        0x045E: "Microsoft",
        0x046D: "Logitech",
        0x04E8: "Samsung",
        0x050D: "Belkin",
        0x054C: "Sony",
        0x05AC: "Apple",
        0x05E3: "Genesys Logic",
        0x0781: "SanDisk",
        0x0B05: "ASUS",
        0x0BC2: "Seagate",
        0x0BDA: "Realtek",
        0x1058: "Western Digital",
        0x12D1: "Huawei",
        0x174C: "ASMedia",
        0x17EF: "Lenovo",
        0x18D1: "Google",
        0x1D5C: "Fresco Logic",
        0x2109: "VIA Labs",
        0x22B8: "Motorola",
        0x2717: "Xiaomi",
        0x291A: "Anker",
        0x413C: "Dell",
        0x8087: "Intel",
    ]

    static func name(for vid: Int) -> String? { table[vid] }
    static func display(_ vid: Int) -> String { name(for: vid) ?? "Vendor \(hex16(vid))" }
}
