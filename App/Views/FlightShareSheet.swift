import SwiftUI

/// Share a flight: a paged carousel of Plain Text, a boarding-pass card and a departures-board card.
/// The cards are shared as images made with ImageRenderer.
struct FlightShareSheet: View {
    let flight: Flight
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var passImage: Image?
    @State private var boardImage: Image?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Share").font(.system(size: 28, weight: .bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            TabView(selection: $page) {
                pageView("Flight Link", "Opens this flight in any browser") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(flight.dep.city) to \(flight.arr.city)").font(.title3.weight(.semibold)).foregroundStyle(.white)
                        Text("\(flight.code) • \(Fmt.date(flight.depSched, flight.dep.timeZone))").foregroundStyle(.white.opacity(0.85))
                        AircraftArt(model: flight.aircraftModel, tail: Color(hex: Airlines.find(flight.airline).color), airline: flight.airline).padding(.top, 14)
                    }
                    .padding(18)
                    .background(LinearGradient(colors: [Color(red: 0.18, green: 0.44, blue: 0.82), Color(red: 0.78, green: 0.86, blue: 0.96)],
                                               startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 22, style: .continuous))
                    .padding(.top, 10)
                }
                .tag(0)
                pageView("Plain Text", "Current details and status") {
                    Text(plainText)
                        .font(.system(size: 13, design: .monospaced))
                        .lineSpacing(2)
                        .frame(maxWidth: 270, alignment: .leading)
                        .padding(16)
                        .background(Color(.systemBackground), in: .rect(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.primary.opacity(0.08)))
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                }
                .tag(1)
                pageView("Boarding Pass", "A pass-style card for your story") {
                    BoardingPassCard(flight: flight).padding(.top, 30)
                }
                .tag(2)
                pageView("Flight Status", "Announce your departure or arrival") {
                    DeparturesBoardCard(flight: flight).padding(.top, 30)
                }
                .tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 7) {
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(i == page ? Color.primary : Color.secondary.opacity(0.4)).frame(width: 7, height: 7)
                }
            }
            .padding(.vertical, 14)

            shareButton
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
        .presentationDetents([.height(600), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.systemBackground))
        .task { render() }
    }

    private func pageView<Content: View>(_ title: String, _ sub: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 22, weight: .bold)).padding(.top, 6)
            Text(sub).font(.system(size: 16)).foregroundStyle(.secondary).padding(.top, 4).padding(.bottom, 18)
            content()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }

    @ViewBuilder private var shareButton: some View {
        switch page {
        case 0:
            let name = UserDefaults.standard.string(forKey: "userName")?.nilIfEmpty
            ShareLink(item: WebLink.url(for: flight, name: name), subject: Text(flight.code),
                      message: Text("\(name.map { "\($0) is flying" } ?? "Follow") \(flight.code) \(flight.dep.city) to \(flight.arr.city)")) {
                buttonLabel("Share Link")
            }
        case 1:
            ShareLink(item: plainText, subject: Text(flight.code)) {
                buttonLabel("Share Text")
            }
        case 2:
            if let passImage {
                ShareLink(item: passImage, preview: SharePreview("\(flight.code) boarding pass", image: passImage)) { buttonLabel("Share") }
            } else {
                buttonLabel("Share").opacity(0.5)
            }
        default:
            if let boardImage {
                ShareLink(item: boardImage, preview: SharePreview("\(flight.code) flight status", image: boardImage)) { buttonLabel("Share") }
            } else {
                buttonLabel("Share").opacity(0.5)
            }
        }
    }

    private func buttonLabel(_ title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "square.and.arrow.up")
            Text(title)
        }
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(Color.blue, in: .capsule)
        .shadow(color: Color.blue.opacity(0.35), radius: 10, y: 6)
    }

    // MARK: Content

    private var plainText: String {
        let f = flight
        func state(_ m: Int) -> String { m >= 2 ? "\(Fmt.duration(Double(m) * 60)) late" : "On Time" }
        func gate(_ word: String, _ terminal: String?, _ gate: String?) -> String {
            "\(word) \(terminal.map { "Terminal \($0) • " } ?? "")Gate \(gate ?? "--")"
        }
        return [
            "\(f.airlineName) \(f.number) on \(Fmt.date(f.depSched, f.dep.timeZone, "d MMM yyyy"))",
            "",
            "\(f.dep.city) to \(f.arr.city)",
            "↗ \(Fmt.time(f.depTime, f.dep.timeZone)) \(f.dep.iata)",
            "(\(state(f.depDelay)))",
            "↘ \(Fmt.time(f.arrTime, f.arr.timeZone)) \(f.arr.iata)",
            "(\(state(f.arrDelay)))",
            "",
            "Flight length \(Fmt.duration(f.duration)).",
            "",
            gate("Departing", f.depTerminal, f.depGate),
            gate("Arriving", f.arrTerminal, f.arrGate),
        ].joined(separator: "\n")
    }

    @MainActor private func render() {
        passImage = snapshot(BoardingPassCard(flight: flight))
        boardImage = snapshot(DeparturesBoardCard(flight: flight))
    }

    @MainActor private func snapshot<V: View>(_ card: V) -> Image? {
        let renderer = ImageRenderer(content: card.padding(24).environment(\.colorScheme, .light))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// Pass-style card: airline and "BOARDING PASS" on top, the route on purple, departure time and seat.
struct BoardingPassCard: View {
    let flight: Flight

    var body: some View {
        let f = flight
        VStack(spacing: 0) {
            HStack {
                Text(f.airlineName.uppercased()).fontWeight(.bold).lineLimit(1)
                Spacer()
                Text("BOARDING PASS")
            }
            .font(.system(size: 11))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.dep.iata)
                    Text("→" + f.arr.iata)
                }
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(.white)
                .padding(10)
                .frame(width: 120, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color(hex: "#5b1fa6"))
                VStack(alignment: .leading, spacing: 1) {
                    Text("DEPARTURE")
                    Text(Fmt.date(f.depSched, f.dep.timeZone, "dd MMM yy").uppercased() + " " + Fmt.time(f.depSched, f.dep.timeZone))
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                    Text("SEAT").padding(.top, 6)
                    Text(f.seat ?? "—").font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                }
                .font(.system(size: 11))
                .foregroundStyle(Color(hex: "#555555"))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.black)
        .frame(width: 320)
        .background(.white)
        .clipShape(.rect(cornerRadius: 6))
        .shadow(color: .black.opacity(0.2), radius: 15, y: 10)
    }
}

/// Departures-board strip: "SYD Departures", then time, destination, flight and remarks.
struct DeparturesBoardCard: View {
    let flight: Flight

    var body: some View {
        let f = flight
        let late = f.depDelay >= 15
        VStack(alignment: .leading, spacing: 8) {
            Text("✈ \(f.dep.iata) Departures").font(.system(size: 17, weight: .bold)).foregroundStyle(Color(hex: "#ffd60a"))
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
                GridRow {
                    ForEach(["TIME", "TO", "FLIGHT", "REMARKS"], id: \.self) { h in
                        Text(h).font(.system(size: 10)).kerning(0.4).foregroundStyle(Color(hex: "#8e8e93"))
                    }
                }
                GridRow {
                    Text(Fmt.time(f.depTime, f.dep.timeZone))
                    Text(f.arr.city).lineLimit(1).minimumScaleFactor(0.7)
                    Text(f.code)
                    Text(late ? "DELAYED" : "ON TIME")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(Color(hex: "#1037ff"), in: .rect(cornerRadius: 3))
                }
                .font(.system(size: 13, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(width: 330, alignment: .leading)
        .background(Color(hex: "#111111"), in: .rect(cornerRadius: 10))
        .shadow(color: .black.opacity(0.3), radius: 15, y: 10)
    }
}
