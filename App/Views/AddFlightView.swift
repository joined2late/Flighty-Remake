import SwiftUI

struct AddFlightView: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (Flight) -> Void

    @State private var query = ""
    @State private var dayOffset = 0
    @State private var customDate = Date.now
    @State private var results: [Flight] = []
    @State private var error: String?
    @State private var loading = false
    @State private var picked: Flight?

    private var date: Date { dayOffset == 99 ? customDate : Calendar.current.date(byAdding: .day, value: dayOffset, to: .now)! }
    private var dateString: String { Fmt.localDay(date, .current) }
    private var parsed: (airline: String, number: String)? { Airlines.parseFlightNumber(query) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Flight number, e.g. QF11", text: $query)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<7, id: \.self) { i in
                                chip(i == 0 ? "Today" : i == 1 ? "Tomorrow" : Fmt.date(Calendar.current.date(byAdding: .day, value: i, to: .now)!, .current, "EEE d"),
                                     on: dayOffset == i) { dayOffset = i }
                            }
                            DatePicker("", selection: $customDate, displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: customDate) { _, _ in dayOffset = 99 }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                } footer: {
                    Text(sourceNote)
                }

                if query.isEmpty {
                    Section("Try") {
                        ForEach(["QF1", "QF11", "VA815", "NZ104", "EK413", "SQ222"], id: \.self) { s in
                            Button(s) { query = s }
                        }
                    }
                } else if parsed == nil {
                    Section { Text("Enter an airline code and number, like QF11.").foregroundStyle(.secondary) }
                } else {
                    Section(parsed.map { "\(Airlines.find($0.airline).name) \($0.airline) \($0.number)" } ?? "") {
                        if loading { HStack { ProgressView(); Text("Searching…").foregroundStyle(.secondary) } }
                        if let error { Text(error).foregroundStyle(.red) }
                        if !loading && error == nil && results.isEmpty { Text("No flights found on this date.").foregroundStyle(.secondary) }
                        ForEach(results) { f in
                            Button { picked = f } label: {
                                HStack(spacing: 12) {
                                    AirlineBadge(code: f.airline, size: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(f.dep.iata) → \(f.arr.iata) · \(Fmt.relativeDay(f.depSched, f.dep.timeZone))").font(.headline)
                                        Text("\(Fmt.time(f.depSched, f.dep.timeZone)) \(f.dep.city) → \(Fmt.time(f.arrSched, f.arr.timeZone)) \(f.arr.city)")
                                            .font(.footnote).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .navigationTitle("Add Flight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: "\(query)|\(dateString)") { await search() }
            .navigationDestination(item: $picked) { f in
                ConfirmAddView(flight: f, onAdd: onAdd)
            }
        }
    }

    private var sourceNote: String {
        switch FlightService.preferred {
        case .demo: "Demo data: any flight number gives a realistic flight. Add an API key in Settings for real flights."
        case .aviationstack: "AviationStack free plan: today's flights only. \(Quota.remaining(.aviationstack)) calls left this month."
        case .aerodatabox: "AeroDataBox: any date. \(Quota.remaining(.aerodatabox)) calls left this month."
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Capsule())
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        error = nil
        guard let p = parsed else { results = []; return }
        // Wait for typing to pause; API calls are precious on the free plans.
        try? await Task.sleep(for: .milliseconds(FlightService.preferred == .demo ? 150 : 900))
        if Task.isCancelled { return }
        loading = true
        defer { loading = false }
        do {
            let r = try await FlightService.search(airline: p.airline, number: p.number, date: dateString)
            if !Task.isCancelled { results = r }
        } catch {
            if !Task.isCancelled { results = []; self.error = error.localizedDescription }
        }
    }
}

struct ConfirmAddView: View {
    let flight: Flight
    let onAdd: (Flight) -> Void
    @State private var seat = ""
    @State private var booking = ""
    @State private var notify = true
    @State private var liveActivity = true

    var body: some View {
        Form {
            Section {
                FlightRow(flight: flight, now: .now, subtitle: "\(flight.dep.city) → \(flight.arr.city)")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section("Your trip") {
                TextField("Seat", text: $seat)
                TextField("Booking reference", text: $booking).textInputAutocapitalization(.characters)
                Toggle("Notifications", isOn: $notify)
                Toggle("Live Activity", isOn: $liveActivity)
            }
            Section {
                Button {
                    var f = flight
                    f.seat = seat.nilIfEmpty
                    f.booking = booking.uppercased().nilIfEmpty
                    f.notify = notify
                    f.liveActivity = liveActivity
                    onAdd(f)
                } label: {
                    Text("Add Flight").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text(flight.source == .demo ? "Demo flight: it boards, takes off and lands on schedule." : "Updates refresh automatically within your free-plan budget.")
            }
        }
        .navigationTitle("Add \(flight.code)")
        .navigationBarTitleDisplayMode(.inline)
    }
}
