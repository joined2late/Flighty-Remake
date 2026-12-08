import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [Route]
    @State private var adding = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let flying = store.friends.filter { $0.flight.map { [.boarding, .departed, .enroute].contains($0.phase(at: now)) } ?? false }
            let upcoming = store.friends.filter { fr in !flying.contains(fr) && (fr.flight.map { $0.arrTime > now } ?? false) }
            let idle = store.friends.filter { fr in !flying.contains(fr) && !upcoming.contains(fr) }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Friends").font(.system(size: 32, weight: .bold, design: .rounded))
                        Spacer()
                        CircleButton("plus", prominent: true) { adding = true }
                        CircleButton("xmark") { dismiss() }
                    }
                    .padding(.top, 18)
                    if store.friends.isEmpty {
                        ContentUnavailableView("No friends yet", systemImage: "person.2", description: Text("Add a friend and their flight to follow it."))
                    }
                    group("In the air", flying, now)
                    group("Upcoming", upcoming, now)
                    group("Not flying", idle, now)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $adding) { AddFriendView().environmentObject(store) }
    }

    @ViewBuilder
    private func group(_ title: String, _ list: [Friend], _ now: Date) -> some View {
        if !list.isEmpty {
            SectionTitle(title)
            ForEach(list) { fr in
                Button { if let f = fr.flight { path.append(.flight(f.id)) } } label: {
                    HStack(spacing: 12) {
                        Text(initials(fr.name))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(hex: fr.colorHex))
                            .frame(width: 44, height: 44)
                            .background(Color(hex: fr.colorHex).opacity(0.22), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fr.name).font(.headline)
                            if let f = fr.flight {
                                let h = f.headline(at: now)
                                (Text("\(f.code) to \(f.arr.city) · ") + Text(h.title.lowercased()).foregroundColor(h.tone.color))
                                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            } else {
                                Text("No upcoming flights").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if let f = fr.flight {
                            Text(f.arr.iata).font(.system(size: 17, weight: .bold, design: .rounded))
                        }
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .foregroundStyle(.primary)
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
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Adding…" : "Add") { Task { await save() } }.disabled(name.isEmpty || saving)
                }
            }
        }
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
