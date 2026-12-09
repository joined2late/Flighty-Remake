import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @State private var adding = false
    /// Friend picked in the filter row; nil shows everyone.
    @State private var selected: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let shown = store.friends.filter { selected == nil || $0.id == selected }
            let flying = shown.filter { $0.flight.map { [.boarding, .departed, .enroute].contains($0.phase(at: now)) } ?? false }
            let upcoming = shown.filter { fr in !flying.contains(fr) && (fr.flight.map { $0.arrTime > now } ?? false) }
            let idle = shown.filter { fr in !flying.contains(fr) && !upcoming.contains(fr) }

            MapScaffold(flights: shown.compactMap(\.flight).filter { $0.isActive(at: now) },
                        onSelect: { path = [.flight($0)] }) {
                SheetHeader(title: "Friends", shareText: "Follow my flights on Window Seat") {
                    Button { adding = true } label: {
                        Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Add Friend")
                }
                HStack(spacing: 12) {
                    Text("Everyone").font(.body).padding(.horizontal, 16).frame(height: 40)
                        .background(Color(.tertiarySystemFill), in: .capsule)
                    Button { adding = true } label: {
                        Label("Add Friend", systemImage: "plus.circle.fill").font(.body.weight(.medium))
                    }
                    .buttonStyle(.plain).foregroundStyle(.blue)
                    Spacer()
                }
                if store.friends.count > 1 { filterRow }
                if store.friends.isEmpty {
                    VStack(spacing: 4) {
                        Text("Add Friends' Flights").font(.headline).foregroundStyle(.secondary)
                        Text("Add a friend to follow their flights, or open a Window Seat link they share.")
                            .font(.subheadline).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 120)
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

    /// "All", then each friend's avatar and first name.
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button { selected = nil } label: { Text("All").padding(.horizontal, 4) }
                        .buttonStyle(selected == nil ? AnyPrimitiveButtonStyle(.glassProminent) : AnyPrimitiveButtonStyle(.glass))
                    ForEach(store.friends) { fr in
                        Button { selected = selected == fr.id ? nil : fr.id } label: {
                            HStack(spacing: 6) {
                                Text(initials(fr.name))
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color(hex: fr.colorHex), in: Circle())
                                Text(fr.name.split(separator: " ").first.map(String.init) ?? fr.name)
                            }
                        }
                        .buttonStyle(selected == fr.id ? AnyPrimitiveButtonStyle(.glassProminent) : AnyPrimitiveButtonStyle(.glass))
                    }
                }
                .font(.subheadline.weight(.medium))
                .padding(.vertical, 4).padding(.horizontal, 2)
            }
        }
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: selected)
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
