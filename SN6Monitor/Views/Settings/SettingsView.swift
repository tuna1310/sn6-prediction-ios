import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Use mock data", isOn: $viewModel.useMockData)
                        .tint(.orange)
                } header: {
                    Text("Data Source")
                } footer: {
                    Text("Keep this enabled to test the app immediately without a running VPS server.")
                }

                Section {
                    TextField("https://miner.example.com", text: $viewModel.serverURLInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(viewModel.useMockData)

                    if let warning = viewModel.insecureURLWarning {
                        Label(warning, systemImage: "exclamationmark.shield.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    SecureField(
                        viewModel.hasSavedToken ? "Enter new token to replace saved token" : "Enter VPS Bearer API token",
                        text: $viewModel.tokenInput
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(viewModel.useMockData)

                    HStack {
                        Label(
                            viewModel.hasSavedToken ? "Token saved in Keychain" : "No token saved",
                            systemImage: viewModel.hasSavedToken ? "lock.shield.fill" : "lock.open"
                        )
                        .font(.caption)
                        .foregroundStyle(viewModel.hasSavedToken ? Color.green : Color.secondary)

                        Spacer()

                        if viewModel.hasSavedToken {
                            Button("Clear Token", role: .destructive) {
                                viewModel.clearSavedToken()
                            }
                            .font(.caption)
                        }
                    }
                } header: {
                    Text("VPS Miner API")
                } footer: {
                    Text("HTTPS is required in live mode. API token is stored exclusively in Apple Keychain and sent via 'Authorization: Bearer <token>'. Never logged or stored in UserDefaults.")
                }

                Section {
                    Toggle("Enable local alerts", isOn: $viewModel.alertsEnabled)

                    Stepper(
                        value: $viewModel.brierDegradationDelta,
                        in: 0.01...0.30,
                        step: 0.01
                    ) {
                        HStack {
                            Text("Brier jump alert")
                            Spacer()
                            Text(String(format: "+%.2f", viewModel.brierDegradationDelta))
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Stepper(
                        value: $viewModel.brierMaxThreshold,
                        in: 0.10...0.50,
                        step: 0.01
                    ) {
                        HStack {
                            Text("Brier max limit")
                            Spacer()
                            Text(String(format: "%.2f", viewModel.brierMaxThreshold))
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text("Notification Permission")
                        Spacer()
                        Text(viewModel.notificationPermissionStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button("Request Notification Permission") {
                        Task { await viewModel.requestNotificationPermission() }
                    }
                } header: {
                    Text("Local Notifications")
                } footer: {
                    Text("Alerts fire when your miner goes offline, Brier Score worsens by at least the configured jump, or exceeds the max limit (lower Brier Score is better). Background checks rely on iOS BGAppRefreshTask.")
                }

                Section {
                    Button("Save Settings") {
                        viewModel.saveSettings()
                    }
                    .fontWeight(.semibold)

                    Button {
                        Task { await viewModel.testConnection() }
                    } label: {
                        HStack {
                            Text("Test Connection")
                            Spacer()
                            if viewModel.isTestingConnection {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.isTestingConnection)
                }

                if let statusFeedback = viewModel.statusFeedback {
                    Section {
                        Label(statusFeedback, systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }

                if let errorFeedback = viewModel.errorFeedback {
                    Section {
                        Label(errorFeedback, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .task {
                await viewModel.refreshNotificationStatus()
            }
        }
    }
}
