import SwiftUI
import ActivityKit

/// Settings: a plain list with icons and section captions. API details live on the Developer page.
struct SettingsView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance: AppearanceSetting = .system
    @AppStorage("userName") private var userName = ""
    @AppStorage("developerMode") private var developerMode = false
    @AppStorage(FavouriteAlerts.settingKey) private var favAlerts = false
    @State private var unit = SharedStore.unit
    @State private var showPreview = false
    /// Row whose details are expanded under it.
    @State private var open: String?
    @State private var confirmLoad = false
    @State private var confirmRemove = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    caption("PROFILE")
                    expanding("pr1", "person", "Your Name", value: userName.isEmpty ? "Not set" : userName) {
                        TextField("Shown on flights you share", text: $userName).textInputAutocapitalization(.words)
                            .padding(.horizontal, 14).frame(height: 46).background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12, style: .continuous))
                    }

                    caption("ALERTS")
                    expanding("al1", "bell", "My Flights", value: "Per flight") {
                        Text("Turn alerts on or off for each flight from its ··· menu: check-in, day-before check, gate, terminal, delay, schedule and aircraft changes, boarding, take-off, landing, belt, a late inbound plane, tight connections, airport delays and time to leave. Alerts come when the app or a background refresh finds the change.")
                        Link("Open iOS Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                    expanding("al2", "person.2", "Friends' Flights", value: "Per friend") {
                        Text("Each friend has their own alerts: everything, only take-off and landing, or off. You also get a reminder at the expected times, even when the app is closed.")
                        ForEach(store.friends) { fr in
                            HStack {
                                Text(fr.name).foregroundStyle(.primary)
                                Spacer()
                                Picker(fr.name, selection: Binding(get: { fr.alerts }, set: { v in store.updateFriend(fr.id) { $0.alerts = v } })) {
                                    ForEach(FriendAlerts.allCases) { Text($0.label).tag($0) }
                                }
                                .labelsHidden()
                            }
                        }
                    }

                    expanding("al3", "star", "Favourite Airports", value: favAlerts ? "On" : "Off") {
                        Toggle("Delay alerts", isOn: $favAlerts)
                        Text("Once a day, in daytime there, each favourite airport is checked for delays and cancellations. It stops by itself when free lookups run low, so your own flights keep updating.")
                    }

                    caption("EXTENSIONS")
                    action("iphone.gen3", "Live Activities",
                           value: ActivityAuthorizationInfo().areActivitiesEnabled ? "On" : "Off in iOS Settings") { showPreview = true }
                    action("lock.iphone", "Lock Screen Widgets") { showPreview = true }
                    action("apps.iphone", "Home Screen Widgets") { showPreview = true }

                    caption("CUSTOMIZE")
                    expanding("cu1", "circle.lefthalf.filled", "Appearance", value: appearance.label) {
                        chips(AppearanceSetting.allCases.map { ($0, $0.label) }, selected: appearance) { appearance = $0 }
                    }
                    expanding("cu2", "ruler", "Units", value: unit == .km ? "Metric" : "Imperial") {
                        chips([(DistanceUnit.km, "Metric (km, °C)"), (DistanceUnit.mi, "Imperial (mi, °F)")], selected: unit) {
                            unit = $0
                            SharedStore.unit = $0
                        }
                    }

                    caption("MANAGE")
                    expanding("ma0", "arrow.up.arrow.down", "Import and Export", value: nil) { ImportExportRows() }
                    action("square.and.arrow.down", "Load Sample Flights") { confirmLoad = true }
                    action("trash", "Remove All Flights") { confirmRemove = true }

                    caption("HELP")
                    expanding("he1", "questionmark.circle", "About Window Seat", value: version) {
                        Text("Window Seat runs on free services only: AviationStack and AeroDataBox free plans for flights, adsb.fi and OpenSky for live positions, adsb.lol for known routes, Open-Meteo for weather, RainViewer for radar, Natural Earth for the offline map outlines, OpenStreetMap for gate numbers (© OpenStreetMap contributors) and Apple Maps. It stops before any monthly limit. Aircraft images are rendered from FlightGear and Flightradar24 3D models (GPL-2.0).")
                    }

                    caption("DEVELOPER")
                    HStack(spacing: 18) {
                        icon("chevron.left.forwardslash.chevron.right")
                        Toggle("Developer Mode", isOn: $developerMode.animation())
                    }
                    .font(.system(size: 19))
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) { Divider() }
                    if developerMode {
                        NavigationLink {
                            DeveloperView().environmentObject(store)
                        } label: {
                            rowLabel("hammer", "Developer", value: "Sources, keys, limits", expanded: false)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Window Seat \(version)")
                        .font(.footnote).italic().foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .fullScreenCover(isPresented: $showPreview) { PreviewGalleryView() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
            .confirmationDialog("Replace your flights and friends with sample flights?", isPresented: $confirmLoad, titleVisibility: .visible) {
                Button("Load Sample Flights", role: .destructive) { store.resetDemo(); dismiss() }
            }
            .confirmationDialog("Remove all your flights and friends?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove All", role: .destructive) { store.removeAll(); dismiss() }
            }
        }
    }

    // MARK: Rows

    private func caption(_ t: String) -> some View {
        Text(t).font(.system(size: 15)).kerning(0.4).padding(.top, 28).padding(.bottom, 6)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 20)).frame(width: 28)
    }

    private func rowLabel(_ symbol: String, _ title: String, value: String?, expanded: Bool) -> some View {
        HStack(spacing: 18) {
            icon(symbol)
            Text(title).font(.system(size: 19))
            Spacer(minLength: 8)
            if let value { Text(value).font(.system(size: 16)).foregroundStyle(.secondary).lineLimit(1) }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.tertiary)
                .rotationEffect(.degrees(expanded ? 90 : 0))
        }
        .padding(.vertical, 15)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { if !expanded { Divider() } }
    }

    private func action(_ symbol: String, _ title: String, value: String? = nil, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { rowLabel(symbol, title, value: value, expanded: false) }
            .buttonStyle(.plain)
    }

    private func expanding<Content: View>(_ key: String, _ symbol: String, _ title: String, value: String?,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy) { open = open == key ? nil : key } } label: {
                rowLabel(symbol, title, value: value, expanded: open == key)
            }
            .buttonStyle(.plain)
            if open == key {
                VStack(alignment: .leading, spacing: 10) { content() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 46)
                    .padding(.top, 4)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) { Divider() }
            }
        }
    }

    private func chips<V: Hashable>(_ options: [(V, String)], selected: V, set: @escaping (V) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.0) { o in
                Button { set(o.0) } label: {
                    Text(o.1)
                        .font(.system(size: 16))
                        .foregroundStyle(o.0 == selected ? Color.blue : Color.primary)
                        .padding(.horizontal, 14).frame(height: 42)
                        .background(o.0 == selected ? Color.blue.opacity(0.1) : Color(.systemBackground), in: .capsule)
                        .overlay(Capsule().stroke(o.0 == selected ? Color.blue.opacity(0.45) : Color.primary.opacity(0.12), lineWidth: o.0 == selected ? 1.5 : 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Data sources, API keys and quotas. Shown when Developer mode is on.
struct DeveloperView: View {
    @EnvironmentObject private var store: FlightStore
    @State private var keys: [APISpace: String] = Dictionary(uniqueKeysWithValues: APISpace.allCases.map { ($0, $0.key ?? "") })
    @State private var tick = 0
    @State private var openskyId = Keychain.get(APIKey.openskyId) ?? ""
    @State private var openskySecret = Keychain.get(APIKey.openskySecret) ?? ""
    @State private var confirmReset = false

    var body: some View {
        Form {
            ForEach(APISpace.allCases) { space in
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            IconTile(symbol: space == .rapid ? "bolt.fill" : "arrow.triangle.2.circlepath", color: statusColor(space))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(space.title).font(.body.weight(.bold))
                                Text(status(space)).font(.subheadline.weight(.semibold)).foregroundStyle(statusColor(space))
                            }
                        }
                        if !(keys[space] ?? "").isEmpty {
                            ProgressView(value: Double(min(space.used, space.limit)), total: Double(space.limit)).tint(statusColor(space))
                            Text("About \(space.used) of \(space.limit) used \(space.monthly ? "this month" : "in total")").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .id("\(space.rawValue)-\(tick)")
                    SecureField("Paste your free key", text: Binding(get: { keys[space] ?? "" }, set: { keys[space] = $0; saveKeys(); tick += 1 }))
                    Link("Get a free key", destination: space.signup)
                    if !space.monthly, space.used > 0 { Button("Start counting again") { space.setUsed(0); tick += 1 } }
                } header: {
                    Text(space.place)
                } footer: {
                    Text(space.detail + (space == .rapid ? " When it runs out, the app carries on with the next key below." : ""))
                }
            }

            Section {
                TextField("Client ID", text: $openskyId).autocorrectionDisabled().textInputAutocapitalization(.never).onSubmit(saveKeys)
                SecureField("Client secret", text: $openskySecret).onSubmit(saveKeys)
            } header: {
                Text("OpenSky")
            } footer: {
                Text("Live plane positions work without an account; an API client raises the daily limit.")
            }

            Section("Diagnostics") {
                LabeledContent("Widget data sharing", value: SharedStore.isSharedContainerAvailable ? "Working" : "Unavailable")
                LabeledContent("Tracked flights", value: "\(store.flights.count)")
                Button("Refresh all flights now") { Task { await store.refresh(manual: true) } }
            }

            Section {
                Button("Remove demo flights", role: .destructive) { store.removeDemo() }
                    .disabled(!store.flights.contains { $0.source == .demo } && !store.friends.contains { $0.flights.contains { $0.source == .demo } })
                Button("Reset demo data", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Remove the sample flights and friends once you're tracking real flights.")
            }
        }
        .navigationTitle("API Keys")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: saveKeys)
        // Saved while typing, so a search waiting for the key finds it as soon as this page closes.
        .onChange(of: [openskyId, openskySecret]) { _, _ in saveKeys() }
        .confirmationDialog("Replace your flights with demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { store.resetDemo() }
        }
    }

    private func status(_ s: APISpace) -> String {
        if (keys[s] ?? "").isEmpty { return s == .rapid ? "No key" : "Empty" }
        if s.remaining < Quota.cost(s.source) { return s.monthly ? "Used up until next month" : "Used up" }
        return APISpace.allCases.first { $0.key != nil && $0.remaining >= Quota.cost($0.source) } == s ? "In use" : "Ready as a backup"
    }

    private func statusColor(_ s: APISpace) -> Color {
        switch status(s) {
        case "In use": .green
        case "Ready as a backup": .blue
        case "No key", "Empty": .gray
        default: .orange
        }
    }

    private func saveKeys() {
        for s in APISpace.allCases { Keychain.set((keys[s] ?? "").trimmingCharacters(in: .whitespacesAndNewlines), for: s.account) }
        Keychain.set(openskyId.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskyId)
        Keychain.set(openskySecret.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskySecret)
    }
}
