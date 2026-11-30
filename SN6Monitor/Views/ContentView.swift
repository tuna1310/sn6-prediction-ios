import SwiftUI

struct ContentView: View {
    @ObservedObject var settingsStore: SettingsStore
    @StateObject private var dashboardViewModel: DashboardViewModel
    @StateObject private var predictionsViewModel: PredictionsViewModel
    @StateObject private var logsViewModel: LogsViewModel
    @StateObject private var settingsViewModel: SettingsViewModel

    @MainActor
    init(
        settingsStore: SettingsStore,
        notificationService: NotificationClientProtocol = NotificationService()
    ) {
        self.settingsStore = settingsStore
        _dashboardViewModel = StateObject(
            wrappedValue: DashboardViewModel(
                settingsStore: settingsStore,
                notificationService: notificationService
            )
        )
        _predictionsViewModel = StateObject(
            wrappedValue: PredictionsViewModel(settingsStore: settingsStore)
        )
        _logsViewModel = StateObject(
            wrappedValue: LogsViewModel(settingsStore: settingsStore)
        )
        _settingsViewModel = StateObject(
            wrappedValue: SettingsViewModel(
                settingsStore: settingsStore,
                notificationService: notificationService
            )
        )
    }

    var body: some View {
        TabView {
            DashboardView(viewModel: dashboardViewModel, settingsStore: settingsStore)
                .tabItem {
                    Label("Dashboard", systemImage: "gauge.medium")
                }

            PredictionsView(viewModel: predictionsViewModel, settingsStore: settingsStore)
                .tabItem {
                    Label("Predictions", systemImage: "chart.bar.doc.horizontal")
                }

            LogsView(viewModel: logsViewModel, settingsStore: settingsStore)
                .tabItem {
                    Label("Logs", systemImage: "terminal")
                }

            SettingsView(viewModel: settingsViewModel)
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
    }
}
