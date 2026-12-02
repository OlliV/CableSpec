import SwiftUI

/// Mac ⟶ cable ⟶ device diagram with animated data and power flow.
struct ConnectionHero: View {
    let port: PortInfo

    var body: some View {
        let accent = Theme.accent(for: port)
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 0) {
                Endpoint(symbol: "laptopcomputer", title: "This Mac", subtitle: port.title, tint: .white)
                    .frame(width: 150)
                CableCanvas(port: port, color: accent)
                    .frame(height: 150)
                    .overlay(alignment: .top) { cableLabel(accent).offset(y: 6) }
                rightEndpoint
                    .frame(width: 150)
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .background(CardBackground(tint: accent, tintStrength: 0.12, radius: 22))
    }

    @ViewBuilder private var rightEndpoint: some View {
        switch port.state {
        case .empty:
            Endpoint(symbol: "questionmark", title: "Empty", subtitle: "Plug something in", tint: .secondary, dashed: true)
        case .cableOnly:
            Endpoint(symbol: "powerplug", title: "Far end free", subtitle: "Connect a device", tint: .secondary, dashed: true)
        case .connected:
            let d = port.device
            Endpoint(symbol: d?.symbol ?? "cable.connector", title: d?.name ?? "Device",
                     subtitle: d?.subtitle ?? "", tint: Theme.accent(for: port))
        }
    }

    @ViewBuilder private func cableLabel(_ accent: Color) -> some View {
        if let c = port.cable {
            HStack(spacing: 6) {
                Pill(text: c.kind.label, color: accent, icon: c.optical ? "light.beacon.max" : "cable.connector.horizontal")
                Pill(text: "e-marker", color: Theme.power, icon: "cpu")
            }
        } else if port.state == .connected && port.isUSBC {
            Pill(text: port.eMarkerPending ? "Reading e-marker…" : "No e-marker", color: Theme.neutral, icon: "questionmark")
        } else if port.state == .cableOnly {
            Pill(text: "e-marked cable", color: Theme.power, icon: "cpu")
        }
    }
}

struct Endpoint: View {
    let symbol: String
    let title: String
    let subtitle: String
    let tint: Color
    var dashed = false

    var body: some View {
        VStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(dashed ? 0.02 : 0.07))
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(dashed ? 0.22 : 0.12),
                                  style: StrokeStyle(lineWidth: 1.2, dash: dashed ? [5, 4] : []))
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(tint)
                    .shadow(color: tint == .white ? .clear : tint.opacity(0.6), radius: 8)
            }
            .frame(width: 78, height: 78)
            VStack(spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// The cable itself: two USB-C plugs, a drooping cord, glowing data packets and power sparks.
struct CableCanvas: View {
    let port: PortInfo
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: port.state != .connected)) { tl in
            Canvas { ctx, size in
                draw(ctx: &ctx, size: size, time: tl.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func draw(ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let mid = size.height * 0.55
        let w = size.width
        let plugLen: CGFloat = 58

        switch port.state {
        case .empty:
            var dash = Path()
            dash.move(to: CGPoint(x: 8, y: mid))
            dash.addLine(to: CGPoint(x: w - 8, y: mid))
            ctx.stroke(dash, with: .color(.white.opacity(0.12)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 8]))
            return
        case .cableOnly:
            let end = CGPoint(x: w * 0.78, y: mid + 26)
            let path = cord(from: CGPoint(x: plugLen, y: mid), to: CGPoint(x: end.x - plugLen + 10, y: end.y), sag: 30)
            strokeCord(ctx: &ctx, path: path, color: color, dim: true)
            drawPlug(ctx: &ctx, tip: CGPoint(x: 0, y: mid), facingLeft: true, chip: true)
            drawPlug(ctx: &ctx, tip: CGPoint(x: end.x + 10, y: end.y), facingLeft: false, chip: false)
            return
        case .connected:
            break
        }

        let a = CGPoint(x: plugLen, y: mid)
        let b = CGPoint(x: w - plugLen, y: mid)
        let path = cord(from: a, to: b, sag: 34)
        let known = port.cable != nil || port.dataLink != nil
        strokeCord(ctx: &ctx, path: path, color: color, dim: !known)
        drawPlug(ctx: &ctx, tip: CGPoint(x: 0, y: mid), facingLeft: true, chip: port.cable != nil)
        drawPlug(ctx: &ctx, tip: CGPoint(x: w, y: mid), facingLeft: false, chip: false)

        let c1 = CGPoint(x: a.x + (b.x - a.x) * 0.3, y: mid + 34)
        let c2 = CGPoint(x: a.x + (b.x - a.x) * 0.7, y: mid + 34)

        // Data packets: speed of travel scales with link rate.
        let gbps = port.dataLink?.gbps ?? port.cable?.speed?.gbps ?? 0
        if gbps > 0 {
            let period = max(0.7, 3.4 - log2(max(gbps, 0.5)) * 0.65)
            let count = 7
            for i in 0..<count {
                let forward = i % 2 == 0
                var t = (time / period + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                if !forward { t = 1 - t }
                let p = bezier(CGFloat(t), a, c1, c2, b)
                let fade = sin(Double.pi * t)
                drawGlowDot(ctx: &ctx, at: p, radius: 3.2, color: color.opacity(0.35 + 0.65 * fade))
            }
        }

        // Power sparks travel from source to sink.
        let powerIn = port.powerIn != nil
        let powerOut = port.powerOut != nil
        if powerIn || powerOut {
            let watts = Double(port.powerIn?.milliwatts ?? port.powerOut?.milliwatts ?? 0) / 1000
            let period = max(1.0, 3.2 - watts / 30)
            for i in 0..<4 {
                var t = (time / period + Double(i) / 4).truncatingRemainder(dividingBy: 1)
                if powerIn { t = 1 - t }
                let p = bezier(CGFloat(t), a, c1, c2, b)
                let fade = sin(Double.pi * t)
                drawSpark(ctx: &ctx, at: CGPoint(x: p.x, y: p.y - 11), color: Theme.power.opacity(0.25 + 0.75 * fade))
            }
        }
    }

    // MARK: drawing helpers

    private func cord(from a: CGPoint, to b: CGPoint, sag: CGFloat) -> Path {
        var p = Path()
        p.move(to: a)
        p.addCurve(to: b,
                   control1: CGPoint(x: a.x + (b.x - a.x) * 0.3, y: max(a.y, b.y) + sag),
                   control2: CGPoint(x: a.x + (b.x - a.x) * 0.7, y: max(a.y, b.y) + sag))
        return p
    }

    private func strokeCord(ctx: inout GraphicsContext, path: Path, color: Color, dim: Bool) {
        let c = dim ? Theme.neutral : color
        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: 9))
            layer.stroke(path, with: .color(c.opacity(dim ? 0.15 : 0.55)), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
        let rect = path.boundingRect
        ctx.stroke(path,
                   with: .linearGradient(Gradient(colors: [c.opacity(0.75), c, c.opacity(0.75)]),
                                         startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)),
                   style: StrokeStyle(lineWidth: 8, lineCap: .round))
        ctx.stroke(path.offsetBy(dx: 0, dy: -1.8), with: .color(.white.opacity(0.28)),
                   style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
    }

    private func drawPlug(ctx: inout GraphicsContext, tip: CGPoint, facingLeft: Bool, chip: Bool) {
        let dir: CGFloat = facingLeft ? 1 : -1
        // Metal shell
        let shellW: CGFloat = 18, shellH: CGFloat = 13
        let shellX = facingLeft ? tip.x : tip.x - shellW
        let shell = Path(roundedRect: CGRect(x: shellX, y: tip.y - shellH / 2, width: shellW, height: shellH), cornerRadius: 6.5)
        ctx.fill(shell, with: .linearGradient(Gradient(colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.8)]),
                                              startPoint: CGPoint(x: 0, y: tip.y - shellH / 2),
                                              endPoint: CGPoint(x: 0, y: tip.y + shellH / 2)))
        // Boot
        let bootW: CGFloat = 44, bootH: CGFloat = 26
        let bootX = facingLeft ? tip.x + 14 : tip.x - 14 - bootW
        let bootRect = CGRect(x: bootX, y: tip.y - bootH / 2, width: bootW, height: bootH)
        let boot = Path(roundedRect: bootRect, cornerRadius: 9)
        ctx.fill(boot, with: .linearGradient(Gradient(colors: [Color(white: 0.30), Color(white: 0.13)]),
                                             startPoint: CGPoint(x: 0, y: bootRect.minY), endPoint: CGPoint(x: 0, y: bootRect.maxY)))
        ctx.stroke(boot, with: .color(.white.opacity(0.14)), lineWidth: 1)
        // Strain relief ridges
        for i in 0..<3 {
            let x = (facingLeft ? bootRect.maxX - 6 : bootRect.minX + 6) - dir * CGFloat(i) * 4
            var r = Path()
            r.move(to: CGPoint(x: x, y: bootRect.minY + 5))
            r.addLine(to: CGPoint(x: x, y: bootRect.maxY - 5))
            ctx.stroke(r, with: .color(.white.opacity(0.08)), lineWidth: 1)
        }
        // E-marker chip glowing inside the boot
        if chip {
            let chipRect = CGRect(x: bootRect.midX - 9, y: tip.y - 5.5, width: 13, height: 11)
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 5))
                l.fill(Path(roundedRect: chipRect.insetBy(dx: -2, dy: -2), cornerRadius: 3), with: .color(Theme.power.opacity(0.7)))
            }
            ctx.fill(Path(roundedRect: chipRect, cornerRadius: 2), with: .color(Color(red: 0.95, green: 0.75, blue: 0.3)))
            for i in 0..<3 {
                let y = chipRect.minY + 2.5 + CGFloat(i) * 3
                ctx.fill(Path(CGRect(x: chipRect.minX - 2, y: y, width: 2, height: 1.2)), with: .color(Theme.power.opacity(0.8)))
                ctx.fill(Path(CGRect(x: chipRect.maxX, y: y, width: 2, height: 1.2)), with: .color(Theme.power.opacity(0.8)))
            }
        }
    }

    private func drawGlowDot(ctx: inout GraphicsContext, at p: CGPoint, radius: CGFloat, color: Color) {
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 4))
            l.fill(Path(ellipseIn: CGRect(x: p.x - radius * 2, y: p.y - radius * 2, width: radius * 4, height: radius * 4)),
                   with: .color(color))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                 with: .color(.white.opacity(0.9)))
    }

    private func drawSpark(ctx: inout GraphicsContext, at p: CGPoint, color: Color) {
        var bolt = Path()
        bolt.move(to: CGPoint(x: p.x + 1.5, y: p.y - 6))
        bolt.addLine(to: CGPoint(x: p.x - 3, y: p.y + 1))
        bolt.addLine(to: CGPoint(x: p.x, y: p.y + 1))
        bolt.addLine(to: CGPoint(x: p.x - 1.5, y: p.y + 6))
        bolt.addLine(to: CGPoint(x: p.x + 3, y: p.y - 1))
        bolt.addLine(to: CGPoint(x: p.x, y: p.y - 1))
        bolt.closeSubpath()
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 3))
            l.fill(bolt, with: .color(color))
        }
        ctx.fill(bolt, with: .color(color))
    }
}

func bezier(_ t: CGFloat, _ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p3: CGPoint) -> CGPoint {
    let mt = 1 - t
    let a = mt * mt * mt, b = 3 * mt * mt * t, c = 3 * mt * t * t, d = t * t * t
    return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p3.x,
                   y: a * p0.y + b * c1.y + c * c2.y + d * p3.y)
}
