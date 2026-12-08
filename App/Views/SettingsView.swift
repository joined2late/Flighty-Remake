import SwiftUI
import ActivityKit

struct SettingsView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance: AppearanceSetting = .system
    @State private var unit = SharedStore.unit
    @State private var source = FlightService.preferred
    @State private var aviationKey = Keychain.get(APIKey.aviationstack) ?? ""
    @State private var adbKey = Keychain.get(APIKey.aerodatabox) ?? ""
    @State private var openskyId = Keychain.get(APIKey.openskyId) ?? ""
    @State private var openskySecret = Keychain.get(APIKey.openskySecret) ?? ""
    @State private var confirmReset = false
    @State private var quotaTick = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        ForEach(AppearanceSetting.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Distance", selection: $unit) {
                        Text("Kilometres").tag(DistanceUnit.km)
                        Text("Miles").tag(DistanceUnit.mi)
                    }
                    .onChange(of: unit) { _, v in SharedStore.unit = v }
                }

                Section {
                    Picker("Flight data", selection: $source) {
                        ForEach(DataSource.allCases) { s in
                            Text(s.label + (FlightService.hasKey(s) ? "" : " (no key)")).tag(s)
                        }
                    }
                    .onChange(of: source) { _, v in FlightService.preferred = v }
                } header: {
                    Text("Data source")
                } footer: {
                    Text("Used when adding flights. Every source here is free; the app stops before a monthly limit so you never pay.")
                }

                Section {
                    SecureField("Access key", text: $aviationKey)
                        .onSubmit { Keychain.set(aviationKey, for: APIKey.aviationstack) }
                    quotaRow(.aviationstack)
                    Link("Get a free key", destination: URL(string: "https://aviationstack.com/signup/free")!)
                } header: {
                    Text("AviationStack")
                } footer: {
                    Text("Free plan: 100 calls a month, current flights only. Each add or refresh uses one call; automatic refreshes are spaced out to fit.")
                }

                Section {
                    SecureField("RapidAPI key", text: $adbKey)
                        .onSubmit { Keychain.set(adbKey, for: APIKey.aerodatabox) }
                    quotaRow(.aerodatabox)
                    Link("Get a free key", destination: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!)
                } header: {
                    Text("AeroDataBox (optional)")
                } footer: {
                    Text("Free Basic plan on RapidAPI. Finds flights on any date with gates, delays and aircraft.")
                }

                Section {
                    TextField("Client ID", text: $openskyId).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .onSubmit { Keychain.set(openskyId, for: APIKey.openskyId) }
                    SecureField("Client secret", text: $openskySecret)
                        .onSubmit { Keychain.set(openskySecret, for: APIKey.openskySecret) }
                } header: {
                    Text("OpenSky (optional)")
                } footer: {
                    Text("Live plane positions are free and work without an account; an OpenSky API client raises the daily limit.")
                }

                Section("Live Activities & widgets") {
                    HStack {
                        Text("Live Activities")
                        Spacer()
                        Text(ActivityAuthorizationInfo().areActivitiesEnabled ? "On" : "Off in iOS Settings").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Widget data sharing")
                        Spacer()
                        Text(SharedStore.isSharedContainerAvailable ? "Working" : "Unavailable").foregroundStyle(.secondary)
                    }
                    Text("Add widgets from the Home Screen or Lock Screen: touch and hold, tap Edit, then Add Widget, and choose Window Seat.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section {
                    Button("Reset demo data", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { saveKeys(); dismiss() }
                }
            }
            .confirmationDialog("Replace your flights with demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { store.resetDemo() }
            }
            .onDisappear { saveKeys() }
        }
    }

    private func quotaRow(_ s: DataSource) -> some View {
        Stepper(value: Binding(get: { Quota.used(s) + quotaTick * 0 }, set: { Quota.set(s, used: $0); quotaTick += 1 }),
                in: 0...Quota.limit(s)) {
            HStack {
                Text("Used this month")
                Spacer()
                Text("\(Quota.used(s)) / \(Quota.limit(s))").foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func saveKeys() {
        Keychain.set(aviationKey.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.aviationstack)
        Keychain.set(adbKey.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.aerodatabox)
        Keychain.set(openskyId.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskyId)
        Keychain.set(openskySecret.trimmingCharacters(in: .whitespacesAndNewlines), for: APIKey.openskySecret)
        if source != .demo && !FlightService.hasKey(source) { source = .demo; FlightService.preferred = .demo }
    }
}
