import SwiftUI
import UserNotifications

@main
struct WindowSeatApp: App {
    @StateObject private var store = FlightStore()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        AirportDirectory.warmUp()
    }

    var body: some Scene {
        WindowGroup {
            AppearanceRoot()
                .environmentObject(store)
        }
        .backgroundTask(.appRefresh(FlightStore.refreshTaskId)) {
            await store.refresh()
        }
    }
}

/// Applies the Light / Dark / System choice and refreshes when the app comes to the foreground.
struct AppearanceRoot: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("appearance") private var appearance: AppearanceSetting = .system
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        RootView()
            .preferredColorScheme(appearance.colorScheme)
            .task { if !ScreenshotMode.isOn { await Notifications.requestPermission() } }
            .task(id: scenePhase) {
                // While the app is open: refresh now, then every two minutes. Lookups still follow the monthly
                // budget (`FlightService.refreshInterval`); live positions are free.
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    await Task { await store.refresh() }.value   // not cancelled halfway when the app closes
                    try? await Task.sleep(for: .seconds(120))
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { store.scheduleBackgroundRefresh() }
            }
    }
}

extension AppearanceSetting {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
