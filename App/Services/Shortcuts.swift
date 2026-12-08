import AppIntents
import Foundation

/// "Hey Siri, check my flight in Window Seat."
struct NextFlightIntent: AppIntent {
    static var title: LocalizedStringResource = "Check My Flight"
    static var description = IntentDescription("Tells you the status of your current or next flight.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let flights = SharedStore.loadFlights() ?? []
        guard let f = SharedStore.featuredFlight(flights) else {
            return .result(dialog: "You have no upcoming flights in Window Seat.")
        }
        let h = f.headline()
        var parts = ["\(f.airlineName) \(f.number) to \(f.arr.city)", "\(h.title)."]
        switch f.phase() {
        case .scheduled, .boarding:
            parts.append("Departs \(Fmt.time(f.depTime, f.dep.timeZone)) from \(f.depGate.map { "gate \($0)" } ?? f.dep.city).")
        case .departed, .enroute:
            parts.append("Arrives \(Fmt.time(f.arrTime, f.arr.timeZone)) local time.")
        case .landed:
            if let b = f.baggage { parts.append("Bags on belt \(b).") }
        default:
            break
        }
        let text = parts.joined(separator: " ")
        return .result(dialog: "\(text)")
    }
}

struct WindowSeatShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextFlightIntent(),
                    phrases: ["Check my flight in \(.applicationName)",
                              "When does my flight land in \(.applicationName)",
                              "\(.applicationName) flight status"],
                    shortTitle: "Check My Flight",
                    systemImageName: "airplane")
    }
}
