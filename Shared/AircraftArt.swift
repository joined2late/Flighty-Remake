import SwiftUI

/// Original side-view aircraft drawings, one per body type, with the tail in the airline's colour.
/// Same shapes as the browser demo (web/src/components/AircraftArt.tsx): keep the numbers in step.
enum AircraftBody {
    case narrow, wide, jumbo, a380, regional, turboprop

    /// Body type from a model name such as "Airbus A350-900" or "Boeing 737 MAX 8".
    init(model: String?) {
        let m = (model ?? "").uppercased()
        func has(_ pattern: String) -> Bool { m.range(of: pattern, options: .regularExpression) != nil }
        if has("A380") { self = .a380 }
        else if has("747") { self = .jumbo }
        else if has("A3[3-5]0|77[0-9]|78[0-9]|76[0-9]|A300|A310|MD-?11|DC-?10") { self = .wide }
        else if has("ATR|DASH|Q[1-4]00|DHC|SAAB|SF340|FOKKER 50|TURBOPROP") { self = .turboprop }
        else if has("CRJ|ERJ|EMB-?1[34]5") { self = .regional }
        else { self = .narrow }
    }

    fileprivate var spec: (h: CGFloat, end: CGFloat, engineW: CGFloat, engineH: CGFloat, engines: Int) {
        switch self {
        case .narrow: (26, 370, 46, 16, 1)
        case .wide: (34, 372, 60, 22, 1)
        case .jumbo: (34, 374, 46, 17, 2)
        case .a380: (46, 374, 48, 18, 2)
        case .regional: (22, 360, 46, 15, 1)
        case .turboprop: (24, 350, 40, 12, 1)
        }
    }
}

struct AircraftArt: View {
    let model: String?
    var tail: Color = .blue

    var body: some View {
        Canvas { ctx, size in
            let scale = min(size.width / 400, size.height / 130)
            ctx.translateBy(x: (size.width - 400 * scale) / 2, y: (size.height - 130 * scale) / 2)
            ctx.scaleBy(x: scale, y: scale)
            draw(&ctx)
        }
        .aspectRatio(400 / 130, contentMode: .fit)
        .accessibilityLabel(model ?? "Aircraft")
    }

    private func draw(_ ctx: inout GraphicsContext) {
        let type = AircraftBody(model: model)
        let s = type.spec
        let cy: CGFloat = 64, top = cy - s.h / 2, bot = cy + s.h / 2, e = s.end
        let skin = Color(red: 0.96, green: 0.965, blue: 0.973)
        let line = Color(red: 0.79, green: 0.81, blue: 0.84)
        let grey = Color(red: 0.84, green: 0.85, blue: 0.88)
        let dark = Color(red: 0.29, green: 0.33, blue: 0.39)
        let tTail = type == .regional || type == .turboprop

        // Wing
        var wing = Path()
        if type == .turboprop {
            wing.addLines([CGPoint(x: 136, y: top - 4), CGPoint(x: 252, y: top - 4), CGPoint(x: 254, y: top - 9), CGPoint(x: 138, y: top - 9)])
        } else {
            let y = bot - 4
            wing.addLines([CGPoint(x: 138, y: y), CGPoint(x: 262, y: y + 5), CGPoint(x: 266, y: y + 9), CGPoint(x: 138, y: y + 8)])
        }
        wing.closeSubpath()
        ctx.fill(wing, with: .color(Color(red: 0.76, green: 0.78, blue: 0.82)))

        // Fuselage
        var body = Path()
        body.move(to: CGPoint(x: 18, y: cy + 3))
        body.addQuadCurve(to: CGPoint(x: 58, y: top), control: CGPoint(x: 20, y: top))
        body.addLine(to: CGPoint(x: e - 75, y: top))
        body.addQuadCurve(to: CGPoint(x: e + 4, y: top - 8), control: CGPoint(x: e - 40, y: top))
        body.addLine(to: CGPoint(x: e + 8, y: top - 5))
        body.addQuadCurve(to: CGPoint(x: e - 78, y: bot), control: CGPoint(x: e - 22, y: bot - 4))
        body.addLine(to: CGPoint(x: 58, y: bot))
        body.addQuadCurve(to: CGPoint(x: 18, y: cy + 3), control: CGPoint(x: 20, y: bot))
        body.closeSubpath()
        ctx.fill(body, with: .color(skin))
        ctx.stroke(body, with: .color(line), lineWidth: 1.2)

        // Upper deck hump (747)
        if type == .jumbo {
            var hump = Path()
            hump.move(to: CGPoint(x: 44, y: top + 6))
            hump.addQuadCurve(to: CGPoint(x: 104, y: top - 14), control: CGPoint(x: 58, y: top - 14))
            hump.addLine(to: CGPoint(x: 150, y: top - 8))
            hump.addLine(to: CGPoint(x: 156, y: top + 1))
            hump.closeSubpath()
            ctx.fill(hump, with: .color(skin))
            ctx.stroke(hump, with: .color(line), lineWidth: 1.2)
            windows(&ctx, y: top - 6, from: 74, to: 140, width: 2.8, color: dark)
        }

        // Fin, in the airline's colour
        var fin = Path()
        fin.move(to: CGPoint(x: e - 70, y: top + 1))
        fin.addLine(to: CGPoint(x: e - 26, y: top - 44))
        fin.addLine(to: CGPoint(x: e - 4, y: top - 44))
        fin.addLine(to: CGPoint(x: e + 4, y: top - 6))
        fin.addQuadCurve(to: CGPoint(x: e - 70, y: top + 1), control: CGPoint(x: e - 30, y: top + 4))
        fin.closeSubpath()
        ctx.fill(fin, with: .color(tail))

        // Tailplane
        var stab = Path()
        if tTail {
            stab.addLines([CGPoint(x: e - 38, y: top - 44), CGPoint(x: e + 14, y: top - 49), CGPoint(x: e + 16, y: top - 45), CGPoint(x: e - 30, y: top - 40)])
        } else {
            stab.addLines([CGPoint(x: e - 44, y: cy - 2), CGPoint(x: e + 10, y: cy - 9), CGPoint(x: e + 13, y: cy - 5), CGPoint(x: e - 34, y: cy + 3)])
        }
        stab.closeSubpath()
        ctx.fill(stab, with: .color(tTail ? tail : Color(red: 0.87, green: 0.89, blue: 0.91)))
        if !tTail { ctx.stroke(stab, with: .color(line), lineWidth: 1) }

        // Cockpit window
        var cockpit = Path()
        cockpit.move(to: CGPoint(x: 24, y: top + 10))
        cockpit.addQuadCurve(to: CGPoint(x: 44, y: top + 4), control: CGPoint(x: 30, y: top + 4))
        cockpit.addLine(to: CGPoint(x: 46, y: top + 11))
        cockpit.closeSubpath()
        ctx.fill(cockpit, with: .color(Color(red: 0.23, green: 0.26, blue: 0.31)))

        // Cabin windows
        if type == .a380 {
            windows(&ctx, y: top + 12, from: 64, to: e - 92, width: 3.2, color: dark)
            windows(&ctx, y: top + 27, from: 60, to: e - 86, width: 3.2, color: dark)
        } else {
            windows(&ctx, y: top + 10, from: 64, to: type == .regional ? e - 128 : e - 92, width: 2.8, color: dark)
        }

        // Engines
        let engineX: CGFloat = type == .regional ? e - 120 : 150
        let engineY: CGFloat = type == .regional ? top - 6 : type == .turboprop ? top - 9 : bot + 1
        for i in 0..<s.engines {
            let k: CGFloat = i == 0 ? 1 : 0.92
            let x = engineX + CGFloat(i) * 62, y = engineY + CGFloat(i) * 2
            let pod = Path(roundedRect: CGRect(x: x, y: y, width: s.engineW * k, height: s.engineH * k), cornerRadius: s.engineH * k / 2)
            ctx.fill(pod, with: .color(grey))
            ctx.stroke(pod, with: .color(Color(red: 0.73, green: 0.75, blue: 0.79)), lineWidth: 1)
            ctx.fill(Path(roundedRect: CGRect(x: x + 2, y: y + 2, width: 7, height: s.engineH * k - 4), cornerRadius: 3),
                     with: .color(Color(red: 0.36, green: 0.38, blue: 0.44)))
            if type == .turboprop {
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4.4, y: y + s.engineH / 2 - 20, width: 4.8, height: 40)),
                         with: .color(Color(red: 0.42, green: 0.45, blue: 0.5).opacity(0.55)))
            }
        }

        // Cheatline
        var cheat = Path()
        cheat.move(to: CGPoint(x: 58, y: bot - 3))
        cheat.addLine(to: CGPoint(x: e - 80, y: bot - 3))
        ctx.stroke(cheat, with: .color(tail.opacity(0.85)), lineWidth: 2.4)
    }

    private func windows(_ ctx: inout GraphicsContext, y: CGFloat, from: CGFloat, to: CGFloat, width: CGFloat, color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: from, y: y))
        p.addLine(to: CGPoint(x: to, y: y))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [3, 4.2]))
    }
}
