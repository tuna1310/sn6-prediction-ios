import SwiftUI

struct LogsView: View {
    @ObservedObject var viewModel: LogsViewModel
    @ObservedObject var settingsStore: SettingsStore

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if settingsStore.useMockData {
                    MockDataBannerView()
                        .padding([.horizontal, .top])
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LogLevelFilter.allCases) { level in
                            Button {
                                viewModel.selectedLevel = level
                            } label: {
                                Text(level.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        viewModel.selectedLevel == level
                                            ? Color.accentColor
                                            : Color(.secondarySystemGroupedBackground)
                                    )
                                    .foregroundStyle(viewModel.selectedLevel == level ? Color.white : Color.primary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }

                contentBody
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Miner Logs")
            .searchable(text: $viewModel.searchText, prompt: "Filter log lines")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Refresh logs")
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
        if viewModel.isLoading && viewModel.entries.isEmpty {
            LoadingStateView(message: "Loading recent miner logs...")
        } else if let errorMessage = viewModel.errorMessage, viewModel.entries.isEmpty {
            ErrorStateView(message: errorMessage) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.filteredEntries.isEmpty {
            EmptyStateView(
                systemImage: "doc.text.magnifyingglass",
                title: "No Logs Available",
                message: viewModel.entries.isEmpty
                    ? "Pull down to fetch the latest 200 log lines from your miner."
                    : "No log lines match the selected level or search filter.",
                actionTitle: viewModel.entries.isEmpty ? "Load Logs" : nil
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

                Section {
                    ForEach(viewModel.filteredEntries) { entry in
                        LogEntryRowView(entry: entry)
                    }
                } header: {
                    if let lastRefreshedAt = viewModel.lastRefreshedAt {
                        Text("Showing \(viewModel.filteredEntries.count) lines • Updated \(lastRefreshedAt.formatted(date: .omitted, time: .standard))")
                    } else {
                        Text("Showing \(viewModel.filteredEntries.count) lines")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await viewModel.refresh()
            }
        }
    }
}

private struct LogEntryRowView: View {
    let entry: LogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(entry.level.rawValue)
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(levelColor.opacity(0.16))
                    .foregroundStyle(levelColor)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                if let timestamp = entry.timestamp {
                    Text(timestamp.formatted(date: .omitted, time: .standard))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text(entry.message)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
    }

    private var levelColor: Color {
        switch entry.level {
        case .error: return .red
        case .warning: return .orange
        case .info: return .blue
        case .debug: return .secondary
        }
    }
}
