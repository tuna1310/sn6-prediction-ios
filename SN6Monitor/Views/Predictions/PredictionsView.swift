import SwiftUI

struct PredictionsView: View {
    @ObservedObject var viewModel: PredictionsViewModel
    @ObservedObject var settingsStore: SettingsStore

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if settingsStore.useMockData {
                    MockDataBannerView()
                        .padding([.horizontal, .top])
                }

                Picker("Filter", selection: $viewModel.selectedFilter) {
                    ForEach(PredictionFilter.allCases) { filter in
                        Text(filterTitle(for: filter)).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                contentBody
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Predictions")
            .searchable(text: $viewModel.searchText, prompt: "Search questions")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Refresh predictions")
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

    @ViewBuilder
    private var contentBody: some View {
        if viewModel.isLoading && viewModel.predictions.isEmpty {
            LoadingStateView(message: "Loading miner predictions...")
        } else if let errorMessage = viewModel.errorMessage, viewModel.predictions.isEmpty {
            ErrorStateView(message: errorMessage) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.filteredPredictions.isEmpty {
            EmptyStateView(
                systemImage: "questionmark.circle",
                title: "No Predictions Found",
                message: viewModel.predictions.isEmpty
                    ? "Your miner has not submitted any predictions yet."
                    : "No predictions match your current filter or search query.",
                actionTitle: viewModel.predictions.isEmpty ? "Refresh" : nil
            ) {
                Task { await viewModel.refresh() }
            }
        } else {
            List {
                if let errorMessage = viewModel.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                ForEach(viewModel.filteredPredictions) { item in
                    PredictionRowView(item: item)
                        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await viewModel.refresh()
            }
        }
    }

    private func filterTitle(for filter: PredictionFilter) -> String {
        switch filter {
        case .all:
            return "All (\(viewModel.predictions.count))"
        case .pending:
            return "Pending (\(viewModel.pendingCount))"
        case .resolved:
            return "Resolved (\(viewModel.resolvedCount))"
        }
    }
}

private struct PredictionRowView: View {
    let item: PredictionItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.question)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                Text("Agent P(Yes):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(item.formattedProbability)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                statusBadge
            }

            ProgressView(value: item.probability ?? 0.0)
                .tint(probabilityTint)

            HStack {
                if let outcomeLabel = item.outcomeLabel {
                    Label("Actual: \(outcomeLabel)", systemImage: item.actualOutcome == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(item.actualOutcome == true ? Color.green : Color.red)
                } else if item.status == .resolved {
                    Text("Actual: N/A")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Awaiting resolution")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let brier = item.itemBrierError {
                    Text(String(format: "Brier: %.4f", brier))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(brier < 0.25 ? Color.green : Color.orange)
                } else if item.status == .resolved {
                    Text("Brier: N/A")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var statusBadge: some View {
        Text(item.status.displayTitle)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (item.status == .resolved ? Color.green : Color.blue).opacity(0.16)
            )
            .foregroundStyle(item.status == .resolved ? Color.green : Color.blue)
            .clipShape(Capsule())
    }

    private var probabilityTint: Color {
        guard let probability = item.probability else { return .secondary }
        if probability >= 0.65 { return .green }
        if probability <= 0.35 { return .orange }
        return .blue
    }
}
