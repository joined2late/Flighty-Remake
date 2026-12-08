import SwiftUI
import ActivityKit

/// Everyday settings: look and feel, units, alerts. API details live on the Developer page.
struct SettingsView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance: AppearanceSetting = .system
    @AppStorage("developerMode") private var developerMode = false
    @State private var unit = SharedStore.unit
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 10) {
                        ForEach(AppearanceSetting.allCases) { a in
                            AppearanceChoice(setting: a, selected: appearance == a) { appearance = a }
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Appearance")
                }

                Section("Units") {
                    Picker("Distance & temperature", selection: $unit) {
                        Text("Metric (km, °C)").tag(DistanceUnit.km)
                        Text("Imperial (mi, °F)").tag(DistanceUnit.mi)
                    }
                    .onChange(of: unit) { _, v in SharedStore.unit = v }
                }

                Section {
                    LabeledContent("Live Activities", value: ActivityAuthorizationInfo().areActivitiesEnabled ? "On" : "Off in iOS Settings")
                    LabeledContent("Notifications", value: "Per flight")
                    Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                        Label("Open iOS Settings", systemImage: "gear")
                    }
                } header: {
                    Text("Alerts")
                } footer: {
                    Text("Turn notifications and Live Activities on or off for each flight from its page.")
                }

                Section {
                    Button { showPreview = true } label: {
                        Label("Preview widgets & Live Activity", systemImage: "rectangle.on.rectangle")
                    }
                    Text("Touch and hold the Home Screen or Lock Screen, tap Edit, then Add Widget, and choose Window Seat.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } header: {
                    Text("Widgets")
                }

                Section {
                    Toggle("Developer mode", isOn: $developerMode.animation())
                    if developerMode {
                        NavigationLink {
                            DeveloperView().environmentObject(store)
                        } label: {
                            Label("Developer", systemImage: "hammer")
                        }
                    }
                } footer: {
                    Text("Flight data sources, API keys and monthly call limits.")
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                } footer: {
                    Text("Window Seat runs entirely on free services.")
                }
            }
            .fullScreenCover(isPresented: $showPreview) { PreviewGalleryView() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
    }
}

/// Phone-shaped preview for System / Light / Dark.
private struct AppearanceChoice: View {
    let setting: AppearanceSetting
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(fill)
                        .frame(height: 84)
                    VStack(spacing: 5) {
                        Capsule().frame(width: 34, height: 6)
                        Capsule().frame(width: 44, height: 6)
                        Capsule().frame(width: 28, height: 6)
                    }
                    .foregroundStyle(setting == .dark ? Color.white.opacity(0.5) : Color.black.opacity(0.25))
                }
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 3 : 1))
                Text(setting.label).font(.footnote.weight(selected ? .semibold : .regular))
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var fill: AnyShapeStyle {
        switch setting {
        case .light: AnyShapeStyle(Color(white: 0.96))
        case .dark: AnyShapeStyle(Color(white: 0.12))
        case .system: AnyShapeStyle(LinearGradient(colors: [Color(white: 0.96), Color(white: 0.12)], startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// Data sources, API keys and quotas. Shown when Developer mode is on.
struct DeveloperView: View {
    @EnvironmentObject private var store: FlightStore
    @State private var source = FlightService.preferred
    @State private var aviationKey = Keychain.get(APIKey.aviationstack) ?? ""
    @State private var adbKey = Keychain.get(APIKey.aerodatabox) ?? ""
    @State private var openskyId = Keychain.get(APIKey.openskyId) ?? ""
    @State private var openskySecret = Keychain.get(APIKey.openskySecret) ?? ""
    @State private var confirmReset = false
    @State private var quotaTick = 0

    var body: some View {
        Form {
            Section {
                Picker("Flight data", selection: $source) {
                    ForEach(DataSource.allCases.filter { $0 != .manual }) { s in
                        Text(s.label + (FlightService.hasKey(s) ? "" : " (no key)")).tag(s)
                    }
                }
                .onChange(of: source) { _, v in
                    saveKeys()
                    FlightService.preferred = FlightService.hasKey(v) ? v : .demo
                    source = FlightService.preferred
                }
            } header: {
                Text("Data source")
            } footer: {
                Text("Used when adding flights. Every source is free; the app stops before a monthly limit so you never pay.")
            }

            Section {
                SecureField("Access key", text: $aviationKey).onSubmit(saveKeys)
                quotaRow(.aviationstack)
                Link("Get a free key", destination: URL(string: "https://aviationstack.com/signup/free")!)
            } header: {
                Text("AviationStack")
            } footer: {
                Text("Free plan: 100 calls a month, current flights only.")
            }

            Section {
                SecureField("RapidAPI key", text: $adbKey).onSubmit(saveKeys)
                quotaRow(.aerodatabox)
                Link("Get a free key", destination: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!)
            } header: {
                Text("AeroDataBox")
            } footer: {
                Text("Free Basic plan. Flights on any date, gates, delays, aircraft and the inbound plane.")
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
                    .disabled(!store.flights.contains { $0.source == .demo } && !store.friends.contains { $0.flight?.source == .demo })
                Button("Reset demo data", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Remove the sample flights and friends once you're tracking real flights.")
            }
        }
        .navigationTitle("Developer")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: saveKeys)
        .confirmationDialog("Replace your flights with demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { store.resetDemo() }
        }
    }

    private func quotaRow(_ s: DataSource) -> some View {
        Stepper(value: Binding(get: { Quota.used(s) + quotaTick * 0 }, set: { Quota.set(s, used: $0); quotaTick += 1 }),
                in: 0...Quota.limit(s)) {
            LabeledContent("Used this month", value: "\(Quota.used(s)) / \(Quota.limit(s))")
        }
    }

    private func saveKeys() {
        Keychain.set(aviationKey.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.aviationstack)
        Keychain.set(adbKey.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.aerodatabox)
        Keychain.set(openskyId.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskyId)
        Keychain.set(openskySecret.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskySecret)
    }
}
