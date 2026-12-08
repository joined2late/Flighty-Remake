import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @State private var adding = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let flying = store.friends.filter { $0.flight.map { [.boarding, .departed, .enroute].contains($0.phase(at: now)) } ?? false }
            let upcoming = store.friends.filter { fr in !flying.contains(fr) && (fr.flight.map { $0.arrTime > now } ?? false) }
            let idle = store.friends.filter { fr in !flying.contains(fr) && !upcoming.contains(fr) }

            MapScaffold(flights: store.friends.compactMap(\.flight).filter { $0.isActive(at: now) },
                        onSelect: { path = [.flight($0)] }) {
                HStack(alignment: .bottom) {
                    AirTitle(title: "Friends", subtitle: flying.isEmpty ? "\(store.friends.count) friends" : "\(flying.count) in the air now")
                    Button { adding = true } label: {
                        Image(systemName: "person.badge.plus").font(.system(size: 16, weight: .medium)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
                if store.friends.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "person.2").font(.largeTitle.weight(.light)).foregroundStyle(.secondary)
                        Text("Follow your friends' flights").font(.headline)
                        Text("Add a friend with their flight number, or open a Window Seat link they share.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).glassCard(padding: 28)
                }
                group("In the air", flying, now)
                group("Upcoming", upcoming, now)
                group("Not flying", idle, now)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $adding) { AddFriendView().environmentObject(store) }
    }

    @ViewBuilder
    private func group(_ title: String, _ list: [Friend], _ now: Date) -> some View {
        if !list.isEmpty {
            AirHeader(title)
            ForEach(list) { fr in
                Button { if let f = fr.flight { path.append(.flight(f.id)) } } label: {
                    HStack(spacing: 14) {
                        Text(initials(fr.name))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(hex: fr.colorHex))
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.tint(Color(hex: fr.colorHex).opacity(0.25)), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fr.name).font(.headline)
                            if let f = fr.flight {
                                let h = f.headline(at: now)
                                Text("\(f.code) to \(f.arr.city)").font(.footnote).foregroundStyle(.secondary)
                                Text(h.title).font(.footnote.weight(.medium)).foregroundStyle(h.tone.color)
                            } else {
                                Text("No upcoming flights").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if let f = fr.flight {
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(f.arr.iata).font(.system(size: 20, weight: .semibold, design: .rounded))
                                if f.phase(at: now).isAirborne {
                                    FlightProgressBar(progress: f.progress(at: now), tint: .green, showPlane: false)
                                        .frame(width: 60, height: 4)
                                }
                            }
                        }
                    }
                    .glassButtonCard(radius: 28, padding: 14)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) { store.removeFriend(fr.id) } label: { Label("Remove", systemImage: "trash") }
                }
            }
        }
    }

    private func initials(_ name: String) -> String {
        name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined().uppercased()
    }
}

struct AddFriendView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var flightNo = ""
    @State private var date = Date.now
    @State private var error: String?
    @State private var saving = false

    private static let colors = ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2", "#FF375F", "#FFD60A"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Their flight (optional), e.g. QF1", text: $flightNo).textInputAutocapitalization(.characters)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Add Friend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Adding…" : "Add", systemImage: "checkmark") { Task { await save() } }
                        .disabled(name.isEmpty || saving)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        saving = true
        defer { saving = false }
        var flight: Flight?
        if !flightNo.isEmpty {
            guard let p = Airlines.parseFlightNumber(flightNo) else { error = "Check the flight number."; return }
            do {
                flight = try await FlightService.search(airline: p.airline, number: p.number, date: Fmt.localDay(date, .current)).first
            } catch {
                self.error = error.localizedDescription; return
            }
            if flight == nil { error = "No flight found on that date."; return }
        }
        store.addFriend(Friend(id: UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces),
                               colorHex: Self.colors.randomElement()!, flight: flight))
        dismiss()
    }
}
