import SwiftUI

@main
struct SN6MonitorApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settingsStore = SettingsStore()

    private let notificationService = NotificationService()
    private let backgroundRefreshManager = BackgroundRefreshManager()

    init() {
        backgroundRefreshManager.register()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                settingsStore: settingsStore,
                notificationService: notificationService
            )
            .task {
                if settingsStore.alertsEnabled {
                    _ = await notificationService.requestAuthorization()
                }
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .background {
                    backgroundRefreshManager.scheduleNextRefresh()
                }
            }
        }
    }
}
