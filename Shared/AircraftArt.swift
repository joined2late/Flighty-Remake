import SwiftUI

/// Side view of the aircraft model, drawn to its real proportions, white with the airline's colour on the fin.
/// The shapes come from Shared/AircraftProfiles.swift, generated from the browser demo's
/// web/src/aircraft/profiles.ts (run `npm run gen:aircraft` in web/ after changing them).
struct AircraftArt: View {
    let model: String?
    var tail: Color = .blue

    private var profile: AircraftProfiles.Profile {
        let key = AircraftArt.key(for: model)
        return AircraftProfiles.all[key] ?? AircraftProfiles.all["a320"]!
    }

    /// Profile key for a model name, using the same rules as the browser demo.
    static func key(for model: String?) -> String {
        let m = (model ?? "").uppercased()
        for (pattern, key) in AircraftProfiles.rules where m.range(of: pattern, options: .regularExpression) != nil {
            return key
        }
        return "a320"
    }

    var body: some View {
        let p = profile
        let (vx, vy, vw, vh) = p.viewBox
        Canvas { ctx, size in
            let scale = min(size.width / vw, size.height / vh)
            ctx.translateBy(x: (size.width - vw * scale) / 2, y: (size.height - vh * scale) / 2)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -vx, y: -vy)
            for s in p.shapes {
                let path = AircraftArt.path(s.d)
                let box = path.boundingRect
                if let shading = shading(s.fill, box) {
                    ctx.fill(path, with: shading)
                }
                if let stroke = s.stroke, s.width > 0 {
                    ctx.stroke(path, with: .color(strokeColor(stroke)), style: StrokeStyle(lineWidth: s.width, lineJoin: .round))
                }
            }
        }
        .aspectRatio(vw / vh, contentMode: .fit)
        .accessibilityLabel(model ?? p.name)
    }

    private func gradient(_ stops: [(Double, Color)], _ box: CGRect) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: stops.map { .init(color: $0.1, location: $0.0) }),
                        startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX, y: box.maxY))
    }

    private func grey(_ v: Double) -> Color { Color(red: v / 255, green: (v + 3) / 255, blue: (v + 8) / 255) }

    private func shading(_ fill: String, _ box: CGRect) -> GraphicsContext.Shading? {
        switch fill {
        case "skin": gradient([(0, .white), (0.45, grey(243)), (0.8, grey(221)), (1, grey(195))], box)
        case "belly": gradient([(0, grey(227)), (1, grey(185))], box)
        case "engine": gradient([(0, grey(242)), (0.5, grey(217)), (1, grey(169))], box)
        case "wing": gradient([(0, grey(210)), (1, grey(163))], box)
        case "engineDark": .color(Color(red: 0.35, green: 0.38, blue: 0.42))
        case "tail": .color(tail)
        case "tailShade": .color(.black.opacity(0.14))
        case "glass": .color(Color(red: 0.16, green: 0.19, blue: 0.23))
        case "line": .color(Color(red: 0.27, green: 0.3, blue: 0.34).opacity(0.35))
        case "prop": .color(Color(red: 0.22, green: 0.24, blue: 0.27).opacity(0.42))
        default: nil
        }
    }

    private func strokeColor(_ kind: String) -> Color {
        switch kind {
        case "door": Color(red: 0.66, green: 0.69, blue: 0.73)
        case "tail": .black.opacity(0.25)
        default: Color(red: 0.6, green: 0.63, blue: 0.67)
        }
    }

    // MARK: Path data

    private static var cache: [String: Path] = [:]
    private static let cacheLock = NSLock()

    /// Reads the absolute M, L, Q, C and Z commands the generator writes (numbers separated by spaces).
    static func path(_ d: String) -> Path {
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let p = cache[d] { return p }

        // Split into (command, numbers) pairs.
        var commands: [(Character, [Double])] = []
        var token = ""
        func flush() {
            if !token.isEmpty, let v = Double(token), !commands.isEmpty { commands[commands.count - 1].1.append(v) }
            token = ""
        }
        for ch in d {
            if ch.isLetter {
                flush()
                commands.append((ch, []))
            } else if ch == " " || ch == "," {
                flush()
            } else if ch == "-" && !token.isEmpty {
                flush(); token = "-"
            } else {
                token.append(ch)
            }
        }
        flush()

        var path = Path()
        for (cmd, n) in commands {
            func p(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
            switch cmd {
            case "M":
                guard n.count >= 2 else { continue }
                path.move(to: p(0))
                var i = 2
                while i + 1 < n.count { path.addLine(to: p(i)); i += 2 }
            case "L":
                var i = 0
                while i + 1 < n.count { path.addLine(to: p(i)); i += 2 }
            case "Q":
                var i = 0
                while i + 3 < n.count { path.addQuadCurve(to: p(i + 2), control: p(i)); i += 4 }
            case "C":
                var i = 0
                while i + 5 < n.count { path.addCurve(to: p(i + 4), control1: p(i), control2: p(i + 2)); i += 6 }
            case "Z":
                path.closeSubpath()
            default:
                break
            }
        }
        cache[d] = path
        return path
    }
}
