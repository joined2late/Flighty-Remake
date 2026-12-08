import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension Tone {
    var color: Color {
        switch self {
        case .green: .green
        case .orange: .orange
        case .red: .red
        case .blue: .blue
        case .neutral: .primary
        }
    }
}

/// Circle badge for an airline: its logo on white once downloaded (see `AirlineLogos`),
/// otherwise its IATA code on a brand colour.
struct AirlineBadge: View {
    let code: String
    var size: CGFloat = 40

    var body: some View {
        let a = Airlines.find(code)
        ZStack {
            if let logo = AirlineLogos.shared.image(for: a.iata) {
                Circle().fill(.white)
                Image(uiImage: logo)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(size * 0.08)
                    .clipShape(Circle())
                Circle().strokeBorder(.black.opacity(0.08), lineWidth: 0.5)
            } else {
                Circle().fill(Color(hex: a.color))
                Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1)
                Text(a.iata)
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: a.text))
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(a.name)
        // Runs in the app only; widgets and Live Activities read the saved files.
        .task(id: a.iata) { await AirlineLogos.shared.fetch([a.iata]) }
    }
}

/// Thin progress bar with an airplane riding on it.
struct FlightProgressBar: View {
    let progress: Double
    var tint: Color = .green
    var showPlane = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: 4)
                Capsule().fill(tint).frame(width: max(0, geo.size.width * progress), height: 4)
                if showPlane {
                    Image(systemName: "airplane")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tint)
                        .offset(x: max(0, min(geo.size.width - 14, geo.size.width * progress - 7)))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
    }
}
