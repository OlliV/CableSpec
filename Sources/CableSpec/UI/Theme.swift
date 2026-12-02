import SwiftUI

enum Theme {
    static let bgTop = Color(red: 0.055, green: 0.063, blue: 0.098)
    static let bgBottom = Color(red: 0.027, green: 0.031, blue: 0.051)
    static let card = Color.white.opacity(0.045)
    static let cardStroke = Color.white.opacity(0.08)
    static let good = Color(red: 0.27, green: 0.85, blue: 0.55)
    static let warn = Color(red: 1.0, green: 0.70, blue: 0.25)
    static let info = Color(red: 0.45, green: 0.70, blue: 1.0)
    static let power = Color(red: 1.0, green: 0.82, blue: 0.25)
    static let neutral = Color(white: 0.55)

    static func tier(_ s: USBSpeed?) -> Color {
        switch s {
        case .usb2: return Color(white: 0.62)
        case .gen1: return Color(red: 0.26, green: 0.56, blue: 1.0)
        case .gen2: return Color(red: 0.13, green: 0.80, blue: 0.78)
        case .gen3: return Color(red: 0.68, green: 0.42, blue: 1.0)
        case .gen4: return Color(red: 1.0, green: 0.42, blue: 0.68)
        case nil: return Color(white: 0.5)
        }
    }

    static func tone(_ t: Insight.Tone) -> Color {
        switch t {
        case .good: return good
        case .info: return info
        case .warn: return warn
        }
    }

    static func accent(for port: PortInfo) -> Color {
        if let c = port.cable { return tier(c.speed) }
        if port.state == .connected, let g = port.dataLink?.gbps {
            return tier(g >= 40 ? .gen3 : g >= 10 ? .gen2 : g >= 5 ? .gen1 : .usb2)
        }
        if port.isChargingMac { return power }
        return neutral
    }
}

/// Card background used across the detail view.
struct CardBackground: View {
    var tint: Color = .white
    var tintStrength: Double = 0.10
    var radius: CGFloat = 16

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(tintStrength), Theme.card],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.04)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }
}

struct SectionHeader: View {
    let title: String
    var icon: String? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).foregroundStyle(.secondary) }
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Spacer()
            trailing
        }
    }
}

struct Pill: View {
    let text: String
    var color: Color = .white
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.14)))
        .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
    }
}
