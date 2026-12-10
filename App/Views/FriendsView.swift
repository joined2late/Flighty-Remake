import SwiftUI

/// Friends: the same rows as My Flights, with the friend's avatar and first name in the left column.
struct FriendsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @State private var adding = false
    /// Friend picked in the Jump To menu; nil shows everyone.
    @State private var selected: String?
    @State private var editing: Friend?
    @AppStorage("userName") private var userName = ""

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let shown = store.friends.filter { selected == nil || $0.id == selected }
            // One row per upcoming flight; friends without one are listed underneath.
            let withFlights = shown.flatMap { fr in fr.flights.filter { $0.isActive(at: now) }.map { FriendFlight(friend: fr, flight: $0) } }
                .sorted { $0.flight.depTime < $1.flight.depTime }
            let idle = shown.filter { fr in !fr.flights.contains { $0.isActive(at: now) } }

            MapScaffold(flights: withFlights.map(\.flight), onSelect: { id in
                path = [.flight(id)]
            }) {
                SheetHeader(title: "Friends", shareText: "Friends' flights") {
                    Menu { jumpMenu } label: {
                        Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("More")
                }
                HStack(spacing: 12) {
                    Menu { jumpMenu } label: {
                        Text(selectedName ?? "Everyone")
                            .font(.body)
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Color(.tertiarySystemFill), in: .capsule)
                    }
                    Button { adding = true } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 26, height: 26).background(Color.blue, in: .circle)
                            Text("Add Friend").font(.body.weight(.medium))
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(.blue)
                    Spacer()
                }
                if withFlights.isEmpty && idle.isEmpty {
                    VStack(spacing: 4) {
                        Text("Add Friends' Flights").font(.headline).foregroundStyle(.secondary)
                        (Text("Add a friend to follow their flights, or tap ") + Text(Image(systemName: "magnifyingglass.circle.fill")) + Text(" Search to add a flight"))
                            .font(.subheadline).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 120)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(withFlights.enumerated()), id: \.element.id) { i, fr in
                            row(fr, last: i == withFlights.count - 1 && idle.isEmpty, now: now)
                        }
                        ForEach(idle) { fr in
                            Button { if let f = fr.flight { path.append(.flight(f.id)) } else { editing = fr } } label: {
                                HStack(spacing: 14) {
                                    FriendAvatar(name: fr.name, colorHex: fr.colorHex)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(fr.name).font(.body.weight(.semibold))
                                        Text(fr.flight.map { "Last flight \($0.code) to \($0.arr.city)" } ?? "No flights yet").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 10).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { friendActions(fr) }
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editing) { EditFriendSheet(friend: $0).environmentObject(store) }
        .sheet(isPresented: $adding) { FriendIntroSheet().environmentObject(store) }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear { 
            let screen = UserDefaults.standard.string(forKey: "screen")
            if screen == "friendIntro" { adding = true }
            if screen == "editFriend" { editing = store.friends.first }
        }
    }

    private struct FriendFlight: Identifiable { let friend: Friend; let flight: Flight; var id: String { friend.id + flight.id } }

    @ViewBuilder private func friendActions(_ fr: Friend) -> some View {
        Button { editing = fr } label: { Label("Edit \(firstName(fr.name))", systemImage: "pencil") }
        Button(role: .destructive) { remove(fr.id) } label: { Label("Remove \(firstName(fr.name))", systemImage: "trash") }
    }

    @ViewBuilder private func row(_ item: FriendFlight, last: Bool, now: Date) -> some View {
        let f = item.flight, fr = item.friend
        Button { path.append(.flight(f.id)) } label: {
                FlightCard(flight: f, now: now, divider: !last,
                           lead: AnyView(FriendLead(friend: fr, airborne: f.phase(at: now).isAirborne)))
            }
            .buttonStyle(.plain)
            .contextMenu { friendActions(fr) }
    }

    private var selectedName: String? {
        guard let selected, let fr = store.friends.first(where: { $0.id == selected }) else { return nil }
        return firstName(fr.name)
    }

    /// "Jump To" menu: Everyone or one friend, then Add Friend, Share My Flights and Remove.
    @ViewBuilder private var jumpMenu: some View {
        Section("Jump To") {
            Button { selected = nil } label: {
                if selected == nil { Label("Everyone", systemImage: "checkmark") } else { Text("Everyone") }
            }
            ForEach(store.friends) { fr in
                Button { selected = fr.id } label: {
                    if selected == fr.id { Label(fr.name, systemImage: "checkmark") } else { Text(fr.name) }
                }
            }
        }
        Section {
            Button { adding = true } label: { Label("Add Friend", systemImage: "person.badge.plus") }
            ShareLink(item: myFlights) { Label("Share My Flights", systemImage: "square.and.arrow.up") }
            if !store.friends.isEmpty {
                Menu {
                    ForEach(store.friends) { fr in Button(fr.name) { editing = fr } }
                } label: { Label("Edit Friend", systemImage: "pencil") }
                Menu {
                    ForEach(store.friends) { fr in
                        Button(role: .destructive) { remove(fr.id) } label: { Text(fr.name) }
                    }
                } label: { Label("Remove Friend", systemImage: "trash") }
            }
        }
    }

    /// My next flights, one line and one link each.
    private var myFlights: String {
        let next = SharedStore.upcoming(store.flights).filter { $0.arrTime > .now }.prefix(5)
        if next.isEmpty { return "No upcoming flights" }
        return next.map { "\($0.code) \($0.dep.city) to \($0.arr.city), \(Fmt.date($0.depSched, $0.dep.timeZone))\n\(WebLink.url(for: $0, name: userName).absoluteString)" }
            .joined(separator: "\n\n")
    }

    private func remove(_ id: String) {
        store.removeFriend(id)
        if selected == id { selected = nil }
    }

    private func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }
}

/// Left column of a friend's row: avatar (with a plane badge while flying) and first name.
private struct FriendLead: View {
    let friend: Friend
    let airborne: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(FriendIntroSheet.initials(friend.name))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Color(hex: friend.colorHex), in: .circle)
                .overlay(alignment: .bottomTrailing) {
                    if airborne {
                        Image(systemName: "airplane").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 20, height: 20)
                            .background(Color(.systemBackground), in: .circle)
                            .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                            .offset(x: 3, y: 3)
                    }
                }
            Text((friend.name.split(separator: " ").first.map(String.init) ?? friend.name).uppercased())
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// Add Friend: a globe with friends' pins, a short explanation, then name and an optional flight.
struct FriendIntroSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var flightNo = ""
    @State private var date = Date.now
    @State private var error: String?
    @State private var saving = false

    private static let colors = ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2", "#FF375F", "#FFD60A"]

    static func initials(_ name: String) -> String {
        name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined().uppercased()
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close")
                }
                globe
                    .frame(maxWidth: .infinity)
                    .frame(height: 320)
                Text("Window Seat Friends").font(.system(size: 30, weight: .bold)).padding(.top, 4)
                Text("Follow the flights of friends and family. Their flights appear on your map and in Friends, and never count in your Passport.")
                    .font(.system(size: 18))
                    .padding(.top, 8).padding(.bottom, 18)
                field("person", "Name", $name)
                    .textInputAutocapitalization(.words)
                field("ticket", "Their flight (optional), e.g. QF1", $flightNo)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(.top, 10)
                if !flightNo.isEmpty {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                        .padding(.horizontal, 14).frame(height: 52)
                        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12, style: .continuous))
                        .padding(.top, 10)
                }
                if let error { Text(error).font(.subheadline).foregroundStyle(.red).padding(.top, 10) }
                Button { Task { await save() } } label: {
                    Text(saving ? "Adding…" : "Continue")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(Color.blue, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(trimmedName.isEmpty || saving)
                .opacity(trimmedName.isEmpty ? 0.5 : 1)
                .padding(.top, 18)
            }
            .padding(20)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func field(_ icon: String, _ placeholder: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 22)
            TextField(placeholder, text: text)
        }
        .font(.system(size: 17))
        .padding(.horizontal, 14).frame(height: 52)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12, style: .continuous))
    }

    // MARK: Illustration

    private var globe: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: "#4b7fe0"), Color(hex: "#183c9a"), Color(hex: "#0c1d55")],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 170))
            .frame(width: 260, height: 260)
            .shadow(color: Color(red: 0.08, green: 0.24, blue: 0.63).opacity(0.35), radius: 30, y: 30)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    pin("Mum", "#ff8a80").offset(x: -20, y: 20)
                    pin("Sam", "#ffb74d").offset(x: 180, y: -10)
                    pin("Alex", "#64b5f6").offset(x: 80, y: 110)
                    tag("DELAYED", bg: Color(hex: "#ff3b30"), fg: .white).offset(x: -10, y: 120)
                    tag("LANDED", bg: Color(hex: "#ffcc00"), fg: .black).offset(x: 190, y: 110)
                    tag("IN 8H 55M", bg: .white, fg: .black).offset(x: 150, y: 200)
                }
            }
    }

    private func pin(_ name: String, _ hex: String) -> some View {
        VStack(spacing: 4) {
            Text(String(name.prefix(1)))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Color(hex: hex), in: .circle)
                .overlay(Circle().stroke(.white, lineWidth: 4))
                .shadow(color: .black.opacity(0.25), radius: 7, y: 6)
            Text(name.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 4).padding(.vertical, 1)
                .background(.white, in: .rect(cornerRadius: 4))
        }
    }

    private func tag(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(bg, in: .rect(cornerRadius: 6))
            .fixedSize()
    }

    // MARK: Saving

    private func save() async {
        saving = true
        defer { saving = false }
        var flight: Flight?
        let number = flightNo.trimmingCharacters(in: .whitespaces)
        if !number.isEmpty {
            guard let p = Airlines.parseFlightNumber(number) else { error = "Check the flight number."; return }
            do {
                flight = try await FlightService.search(airline: p.airline, number: p.number, date: Fmt.localDay(date, .current)).first
            } catch {
                self.error = error.localizedDescription
                return
            }
            if flight == nil { error = "No flight found on that date."; return }
        }
        store.addFriend(Friend(id: UUID().uuidString, name: trimmedName,
                               colorHex: Self.colors.randomElement()!, flight: flight))
        dismiss()
    }
}
