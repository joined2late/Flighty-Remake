import SwiftUI
import UserNotifications

@main
struct WindowSeatApp: App {
    @StateObject private var store = FlightStore()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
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
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.refresh() } }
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
