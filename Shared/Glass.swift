import SwiftUI

// Liquid Glass building blocks (iOS 26). Content floats on glass over the map.

extension View {
    /// A soft tile inside the frosted panel (the panel itself is the glass).
    func glassCard(radius: CGFloat = 26, padding: CGFloat = 18, tint: Color? = nil) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.map { AnyShapeStyle($0.opacity(0.12)) } ?? AnyShapeStyle(.fill.quaternary),
                        in: .rect(cornerRadius: radius, style: .continuous))
    }

    /// Tappable tile: same look, with a full-size hit area.
    func glassButtonCard(radius: CGFloat = 26, padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.fill.quaternary, in: .rect(cornerRadius: radius, style: .continuous))
            .contentShape(.rect(cornerRadius: radius))
    }
}

/// Small glass capsule for status labels ("On time", "Delayed 25m").
struct GlassPill: View {
    let text: String
    var tone: Tone = .neutral
    var icon: String?

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.caption2.weight(.bold)) }
            Text(text).font(.caption.weight(.semibold))
        }
        .foregroundStyle(tone == .neutral ? Color.primary : tone.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(tone == .neutral ? .regular : .regular.tint(tone.color.opacity(0.18)), in: .capsule)
    }
}

/// Airy section header: light, small caps.
struct AirHeader: View {
    let text: String
    var trailing: String?
    init(_ text: String, trailing: String? = nil) { self.text = text; self.trailing = trailing }

    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.caption.weight(.semibold))
                .kerning(0.8)
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 14)
        .padding(.bottom, 0)
    }
}

/// Big, light screen title used at the top of each tab.
struct AirTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }
}
