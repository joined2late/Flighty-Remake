import SwiftUI

/// Add a flight that search can't find: airports and date are required, everything else optional.
/// Times are entered as local times at each airport. Flights added here never use the monthly API budget.
struct ManualFlightView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    var prefill: String = ""
    /// Known route and date, when search found where a flight goes but not when.
    var route: (from: String, to: String)?
    var date: Date?
    /// A scanned boarding pass: its seat, booking code and class are kept.
    var pass: PassLeg?
    var onAdded: (String) -> Void = { _ in }

    @State private var flightNo = ""
    @State private var from = ""
    @State private var to = ""
    @State private var day = Date.now
    @State private var depTime = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
    @State private var arrTime = Calendar.current.date(bySettingHour: 11, minute: 0, second: 0, of: .now) ?? .now
    @State private var arrivesNextDay = false
    @State private var seat = ""
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                if pass != nil { Section { Text("A boarding pass doesn't hold the times. Enter them below.").foregroundStyle(.secondary) } }
                Section {
                    TextField("From (airport code, e.g. SYD)", text: $from)
                    TextField("To (airport code, e.g. MEL)", text: $to)
                    DatePicker("Date", selection: $day, displayedComponents: .date)
                } header: {
                    Text("Required")
                }
                Section {
                    TextField("Flight number, e.g. QF400", text: $flightNo)
                    DatePicker("Departs (local time)", selection: $depTime, displayedComponents: .hourAndMinute)
                    DatePicker("Arrives (local time)", selection: $arrTime, displayedComponents: .hourAndMinute)
                    Toggle("Arrives the next day", isOn: $arrivesNextDay)
                    TextField("Seat", text: $seat)
                } header: {
                    Text("Optional")
                } footer: {
                    Text("Flights entered by hand keep the times you give them. The times don't update, but the plane's live position shows while it flies if it can be found by flight number.")
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .navigationTitle("Add Manually")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Adding…" : "Add", systemImage: "checkmark") { Task { await save() } }
                        .disabled(from.count < 3 || to.count < 3 || saving)
                }
            }
            .onAppear {
                if flightNo.isEmpty { flightNo = prefill }
                if let route, from.isEmpty, to.isEmpty { from = route.from; to = route.to }
                if let date { day = date }
                if let pass, seat.isEmpty { seat = pass.seat ?? "" }
            }
        }
    }

    private func place(_ code: String) async -> Place? {
        let c = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard c.count == 3, c.allSatisfy(\.isLetter) else { return nil }
        if let p = Airports.find(c) { return p }
        let p = await AirportDirectory.complete(Place(iata: c, name: c, city: c, lat: 0, lon: 0, tz: TimeZone.current.identifier))
        return p.lat == 0 && p.lon == 0 ? nil : p
    }

    /// Combines the picked day with a time of day, read as local time at `tz`.
    private func combine(_ dayDate: Date, _ time: Date, in tz: TimeZone, addDays: Int = 0) -> Date {
        let cal = Calendar.current
        let d = cal.dateComponents([.year, .month, .day], from: dayDate)
        let t = cal.dateComponents([.hour, .minute], from: time)
        var local = Calendar(identifier: .gregorian)
        local.timeZone = tz
        let base = local.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: t.hour, minute: t.minute)) ?? dayDate
        return local.date(byAdding: .day, value: addDays, to: base) ?? base
    }

    private func save() async {
        saving = true
        defer { saving = false }
        error = nil
        guard let dep = await place(from) else { error = "Airport \(from.uppercased()) not found. Use its 3-letter code."; return }
        guard let arr = await place(to) else { error = "Airport \(to.uppercased()) not found. Use its 3-letter code."; return }
        guard dep.iata != arr.iata else { error = "Departure and arrival airports are the same."; return }

        let parsed = Airlines.parseFlightNumber(flightNo)
        let depAt = combine(day, depTime, in: dep.timeZone)
        var arrAt = combine(day, arrTime, in: arr.timeZone, addDays: arrivesNextDay ? 1 : 0)
        // Arrival must come after departure: roll forward a day if the times say otherwise.
        if arrAt <= depAt { arrAt = arrAt.addingTimeInterval(24 * 3600) }
        guard arrAt.timeIntervalSince(depAt) < 30 * 3600 else { error = "Check the times: the flight would be over 30 hours."; return }

        let airline = parsed?.airline ?? "ZZ"
        let number = parsed?.number ?? "\(dep.iata)\(arr.iata)"
        let id = "manual-\(airline)\(number)-\(dep.iata)-\(Int(depAt.timeIntervalSince1970))"
        var f = Flight(id: id, airline: airline, number: number, dep: dep, arr: arr,
                       depSched: depAt, arrSched: arrAt,
                       distanceKm: Geo.distanceKm(dep, arr),
                       seat: seat.trimmingCharacters(in: .whitespaces).nilIfEmpty,
                       source: .manual, updatedAt: .now)
        if let pass { f.booking = pass.booking; f.cabin = pass.cabin }
        let saved = store.add(f)
        dismiss()
        onAdded(saved)
    }
}
