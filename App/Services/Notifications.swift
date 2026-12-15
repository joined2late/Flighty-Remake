import Foundation
import UserNotifications

/// Shows alerts as banners even while Window Seat is open (most refreshes happen in the foreground).
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

/// Local notifications: reminders at known times, plus alerts when a refresh finds a change.
enum Notifications {
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Schedule time-based reminders for upcoming flights (replaces earlier ones).
    static func schedule(_ flights: [Flight], friends: [Friend] = [], now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        var items: [(at: Date, id: String, title: String, body: String)] = []
        func add(_ at: Date, _ id: String, _ title: String, _ body: String) { items.append((at: at, id: id, title: title, body: body)) }
        for f in flights where f.notify && f.arrTime > now && f.phase(at: now) != .cancelled {
            add(f.depTime.addingTimeInterval(-3 * 3600), "\(f.id)-0", "\(f.code) departs in 3 hours", "\(f.code) to \(f.arr.city) leaves from \(gate(f.depTerminal, f.depGate)) at \(Fmt.time(f.depTime, f.dep.timeZone)).")
            add(f.depTime.addingTimeInterval(-40 * 60), "\(f.id)-1", "\(f.code) boarding", "Boarding should start now\(f.depGate.map { " at gate \($0)" } ?? "").")
            add(f.arrTime.addingTimeInterval(-30 * 60), "\(f.id)-2", "\(f.code) landing soon", "Lands in \(f.arr.city) in about 30 minutes at \(Fmt.time(f.arrTime, f.arr.timeZone))\(f.baggage.map { ". Bags on belt \($0)" } ?? "").")
            if f.checklist?.contains("checkin") != true {
                let h = Monitor.checkInHours(f.airline)
                add(Monitor.checkInOpens(f), "\(f.id)-ci", "Check in for \(f.code)", "\(Airlines.find(f.airline).name) check-in usually opens \(h) hours before departure. \(f.dep.iata) to \(f.arr.iata) at \(Fmt.time(f.depTime, f.dep.timeZone)).")
            }
            if f.isReal {
                // 7 pm the evening before, departure time zone: a nudge to open the app, which runs the day-before check.
                var cal = Calendar(identifier: .gregorian); cal.timeZone = f.dep.timeZone
                if let day = cal.date(byAdding: .day, value: -1, to: f.depSched),
                   let evening = cal.date(bySettingHour: 19, minute: 0, second: 0, of: day),
                   f.depTime.timeIntervalSince(evening) > 6 * 3600 {
                    add(evening, "\(f.id)-db", "\(f.code) tomorrow at \(Fmt.time(f.depTime, f.dep.timeZone))", "Open Window Seat to check for changes to time, terminal or status.")
                }
            }
            if let leave = f.leaveTime, let plan = f.leave {
                add(leave, "\(f.id)-3", "Leave for \(f.dep.iata) now", "\(Fmt.duration(Double(plan.drive) * 60)) drive for \(f.code) at \(Fmt.time(f.depTime, f.dep.timeZone)).")
            }
        }
        // Free sideloaded apps can't receive push messages, so these go out at the expected times even if the app stays closed.
        for fr in friends where fr.alerts != .off {
            for f in fr.flights where f.arrTime > now && f.phase(at: now) != .cancelled && f.source != .demo {
                if fr.alerts != .landed { add(f.depTime, "\(f.id)-f0", "\(fr.name) is due to take off", "\(f.code) \(f.dep.city) to \(f.arr.city), due at \(Fmt.time(f.arrTime, f.arr.timeZone)).") }
                add(f.arrTime, "\(f.id)-f1", "\(fr.name) is due to land", "\(f.code) is expected in \(f.arr.city) now\(f.arrTerminal.map { ", Terminal \($0)" } ?? "").")
            }
        }
        // iOS keeps at most 64 pending notifications: the soonest ones win.
        for item in items.filter({ $0.at > now }).sorted(by: { $0.at < $1.at }).prefix(60) {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, item.at.timeIntervalSince(now)), repeats: false)
            center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    /// Compare old and new data for a flight and notify about what changed. Friends' flights follow the friend's alert level.
    static func notifyChanges(old: Flight, new: Flight, friend: Friend? = nil) {
        guard friend.map({ $0.alerts != .off }) ?? new.notify else { return }
        var lines: [String] = []
        if friend == nil || friend?.alerts == .all {
            if old.depGate != new.depGate, let g = new.depGate { lines.append("Departure gate is now \(g)") }
            if old.depTerminal != new.depTerminal, let t = new.depTerminal { lines.append("Departure terminal is now \(t)") }
            if abs(old.depDelay - new.depDelay) >= 10 { lines.append("Departure \(Fmt.delay(new.depDelay).lowercased()): \(Fmt.time(new.depTime, new.dep.timeZone))") }
            if abs(old.arrDelay - new.arrDelay) >= 10 { lines.append("Arrival \(Fmt.delay(new.arrDelay).lowercased()): \(Fmt.time(new.arrTime, new.arr.timeZone))") }
            if old.baggage != new.baggage, let b = new.baggage { lines.append("Baggage belt \(b)") }
            if old.arrGate != new.arrGate, let g = new.arrGate { lines.append("Arrival gate is now \(g)") }
            if old.arrTerminal != new.arrTerminal, let t = new.arrTerminal { lines.append("Arrival terminal is now \(t)") }
            if abs(old.depSched.timeIntervalSince(new.depSched)) >= 300 {
                lines.append("Schedule changed: departs \(Fmt.time(new.depSched, new.dep.timeZone)), was \(Fmt.time(old.depSched, old.dep.timeZone))")
            }
            if let a = old.aircraftModel, let b = new.aircraftModel, a != b { lines.append("Aircraft changed to \(b)") }
            if old.apiStatus != new.apiStatus, let st = new.apiStatus, !alreadyTold("\(new.id)-st-\(st.rawValue)") {
                switch st {
                case .boarding: lines.append("Boarding\(new.depGate.map { " at gate \($0)" } ?? "")")
                case .gateClosed: lines.append("Gate closed")
                // Only after the landing was told, so one refresh doesn't say both.
                case .arrived where old.phase(at: old.updatedAt) == .landed: lines.append("At the gate in \(new.arr.city)")
                default: break
                }
            }
        }
        // The phase before this refresh, judged at the time of that data, so a landing is noticed however late the refresh is.
        let before = old.phase(at: old.updatedAt), after = new.phase()
        if before != after, alreadyTold("\(new.id)-\(after.isAirborne ? "air" : after.rawValue)") {
            // Said once already.
        } else if !before.isAirborne && after.isAirborne {
            if friend?.alerts != .landed { lines.append("Took off from \(new.dep.city)") }
        } else if before != after {
            switch after {
            case .landed where new.arrTime > .now.addingTimeInterval(-3 * 3600):
                let d = new.arrDelay
                lines.append("Landed in \(new.arr.city) at \(Fmt.time(new.landing ?? new.arrTime, new.arr.timeZone))" + (d >= 5 ? ", \(Fmt.duration(Double(d) * 60)) late" : d <= -5 ? ", \(Fmt.duration(Double(-d) * 60)) early" : ""))
            case .cancelled: lines.append("Flight cancelled")
            case .diverted: lines.append("Flight diverted")
            default: break
            }
        }
        guard !lines.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = (friend.map { "\($0.name): " } ?? "") + "\(new.code) · \(new.dep.iata) → \(new.arr.iata)"
        content.body = lines.joined(separator: "\n")
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// An alert right away about one flight.
    static func post(_ f: Flight, _ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = "\(f.code) · \(title)"
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// True the second time it's asked about the same event.
    static func alreadyTold(_ key: String) -> Bool {
        var told = UserDefaults.standard.stringArray(forKey: "alerts.told") ?? []
        if told.contains(key) { return true }
        told.append(key)
        UserDefaults.standard.set(Array(told.suffix(300)), forKey: "alerts.told")
        return false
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
