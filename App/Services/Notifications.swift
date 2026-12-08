import Foundation
import UserNotifications

/// Local notifications: reminders at known times, plus alerts when a refresh finds a change.
enum Notifications {
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Schedule time-based reminders for upcoming flights (replaces earlier ones).
    static func schedule(_ flights: [Flight], now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for f in flights where f.notify && f.arrTime > now {
            guard f.phase(at: now) != .cancelled else { continue }
            let items: [(Date, String, String)] = [
                (f.depTime.addingTimeInterval(-3 * 3600), "Time to get going ✈︎", "\(f.code) to \(f.arr.city) leaves in 3 hours from \(gate(f.depTerminal, f.depGate)) at \(Fmt.time(f.depTime, f.dep.timeZone)). Safe travels!"),
                (f.depTime.addingTimeInterval(-40 * 60), "Boarding soon", "\(f.code) should be boarding around now\(f.depGate.map { " at gate \($0)" } ?? ""). Have a great flight!"),
                (f.arrTime.addingTimeInterval(-30 * 60), "Almost there!", "\(f.code) lands in \(f.arr.city) in about 30 minutes, at \(Fmt.time(f.arrTime, f.arr.timeZone))\(f.baggage.map { ". Bags on belt \($0)" } ?? "")."),
            ]
            for (i, item) in items.enumerated() where item.0 > now {
                let content = UNMutableNotificationContent()
                content.title = item.1
                content.body = item.2
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: item.0.timeIntervalSince(now), repeats: false)
                center.add(UNNotificationRequest(identifier: "\(f.id)-\(i)", content: content, trigger: trigger))
            }
        }
    }

    /// Compare old and new data for a flight and notify about what changed.
    static func notifyChanges(old: Flight, new: Flight) {
        guard new.notify else { return }
        var lines: [String] = []
        if old.depGate != new.depGate, let g = new.depGate { lines.append("Departure gate is now \(g)") }
        if old.depTerminal != new.depTerminal, let t = new.depTerminal { lines.append("Departure terminal is now \(t)") }
        if abs(old.depDelay - new.depDelay) >= 10 { lines.append("Departure \(Fmt.delay(new.depDelay).lowercased()): \(Fmt.time(new.depTime, new.dep.timeZone))") }
        if abs(old.arrDelay - new.arrDelay) >= 10 { lines.append("Arrival \(Fmt.delay(new.arrDelay).lowercased()): \(Fmt.time(new.arrTime, new.arr.timeZone))") }
        if old.baggage != new.baggage, let b = new.baggage { lines.append("Baggage belt \(b)") }
        if old.phase() != new.phase() {
            switch new.phase() {
            case .enroute, .departed: lines.append("Took off from \(new.dep.city)")
            case .landed: lines.append("Landed in \(new.arr.city)")
            case .cancelled: lines.append("Flight cancelled")
            case .diverted: lines.append("Flight diverted")
            default: break
            }
        }
        guard !lines.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(new.code) · \(new.dep.iata) → \(new.arr.iata)"
        content.body = lines.joined(separator: "\n")
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    private static func gate(_ terminal: String?, _ gate: String?) -> String {
        switch (terminal, gate) {
        case let (t?, g?): "Terminal \(t), gate \(g)"
        case let (t?, nil): "Terminal \(t)"
        case let (nil, g?): "gate \(g)"
        default: "the airport"
        }
    }
}
