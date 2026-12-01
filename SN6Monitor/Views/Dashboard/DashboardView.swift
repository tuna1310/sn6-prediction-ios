import SwiftUI

struct DashboardView: View {
    @ObservedObject var viewModel: DashboardViewModel
    @ObservedObject var settingsStore: SettingsStore

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.status == nil {
                    LoadingStateView(message: "Fetching miner status...")
                } else if let errorMessage = viewModel.errorMessage, viewModel.status == nil {
                    ErrorStateView(message: errorMessage) {
                        Task { await viewModel.refresh() }
                    }
                } else if let status = viewModel.status {
                    dashboardContent(status: status)
                } else {
                    EmptyStateView(
                        systemImage: "server.rack",
                        title: "No Miner Status Yet",
                        message: "Pull to refresh or tap below to fetch status from your SN6 miner.",
                        actionTitle: "Load Status"
                    ) {
                        Task { await viewModel.refresh() }
                    }
                }
            }
            .navigationTitle("SN6 Monitor")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        if viewModel.isLoading {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .accessibilityLabel("Refresh status")
                    .disabled(viewModel.isLoading)
                }
            }
            .task {
                await viewModel.loadIfNeeded()
            }
            .onChange(of: settingsStore.useMockData) { _ in
                Task { await viewModel.refresh() }
            }
        }
    }

    private func dashboardContent(status: MinerStatus) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                if settingsStore.useMockData {
                    MockDataBannerView()
                }

                if let errorMessage = viewModel.errorMessage {
                    inlineErrorBanner(message: errorMessage)
                }

                if !viewModel.triggeredAlerts.isEmpty {
                    alertsCard(alerts: viewModel.triggeredAlerts)
                }

                statusHeaderCard(status: status)

                LazyVGrid(columns: columns, spacing: 12) {
                    metricCard(
                        title: "Uptime",
                        value: status.formattedUptime,
                        subtitle: uptimeSubtitle(for: status),
                        systemImage: "clock.fill",
                        tint: .blue
                    )

                    metricCard(
                        title: "Predictions",
                        value: status.formattedTotalPredictions,
                        subtitle: "Questions answered",
                        systemImage: "list.bullet.clipboard.fill",
                        tint: .indigo
                    )

                    metricCard(
                        title: "Brier Score",
                        value: status.formattedBrierScore,
                        subtitle: brierSubtitle(for: status),
                        systemImage: "chart.line.downtrend.xyaxis",
                        tint: brierTint(for: status)
                    )

                    metricCard(
                        title: "Subnet Rank",
                        value: status.formattedSubnetRank,
                        subtitle: subnetRankSubtitle(for: status),
                        systemImage: "trophy.fill",
                        tint: .orange
                    )
                }

                footerInfo(status: status)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .refreshable {
            await viewModel.refresh()
        }
    }

    private func statusHeaderCard(status: MinerStatus) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill((status.isOnline ? Color.green : Color.red).opacity(0.16))
                    .frame(width: 52, height: 52)
                Image(systemName: status.isOnline ? "checkmark.shield.fill" : "xmark.octagon.fill")
                    .font(.title2)
                    .foregroundStyle(status.isOnline ? Color.green : Color.red)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Numinous Subnet 6 Miner")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text(status.isOnline ? "ONLINE" : "OFFLINE")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(status.isOnline ? Color.green : Color.red)
                    Circle()
                        .fill(status.isOnline ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                }
            }

            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func metricCard(
        title: String,
        value: String,
        subtitle: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Text(value)
                .font(.title2.weight(.bold))
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func alertsCard(alerts: [MinerAlert]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Recent Alerts", systemImage: "bell.badge.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.red)
            ForEach(alerts, id: \.identifier) { alert in
                VStack(alignment: .leading, spacing: 2) {
                    Text(alert.title)
                        .font(.caption.weight(.semibold))
                    Text(alert.body)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func inlineErrorBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(10)
        .background(Color.red.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func uptimeSubtitle(for status: MinerStatus) -> String {
        guard status.uptimeSeconds != nil else { return "Uptime unavailable" }
        return status.isOnline ? "Continuous runtime" : "Miner stopped"
    }

    private func brierSubtitle(for status: MinerStatus) -> String {
        guard status.brierScore != nil else { return "No resolved score yet" }
        return status.beatsBaseline5050 ? "Better than 0.2500" : "Above 0.2500 baseline"
    }

    private func brierTint(for status: MinerStatus) -> Color {
        guard let brier = status.brierScore else { return .secondary }
        return brier <= settingsStore.brierMaxThreshold ? .green : .red
    }

    private func subnetRankSubtitle(for status: MinerStatus) -> String {
        let subnetLabel = status.netuid.map { "SN\($0)" } ?? "SN6"
        return status.minerUID.map { "UID \($0) • \(subnetLabel)" } ?? "Bittensor \(subnetLabel)"
    }

    private func footerInfo(status: MinerStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let serverDate = status.updatedAt {
                Text("Server report: \(serverDate.formatted(date: .abbreviated, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let lastRefreshedAt = viewModel.lastRefreshedAt {
                Text("Last checked: \(lastRefreshedAt.formatted(date: .omitted, time: .standard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}
