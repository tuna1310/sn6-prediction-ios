import Foundation

public struct MockAPIClient: APIClientProtocol, Sendable {
    public var simulatedDelayNanoseconds: UInt64
    public var mockStatus: MinerStatus
    public var mockPredictions: [PredictionItem]
    public var mockLogs: [LogEntry]
    public var forcedError: APIError?

    public init(
        simulatedDelayNanoseconds: UInt64 = 250_000_000,
        mockStatus: MinerStatus = MockAPIClient.defaultStatus,
        mockPredictions: [PredictionItem] = MockAPIClient.defaultPredictions,
        mockLogs: [LogEntry] = MockAPIClient.defaultLogs,
        forcedError: APIError? = nil
    ) {
        self.simulatedDelayNanoseconds = simulatedDelayNanoseconds
        self.mockStatus = mockStatus
        self.mockPredictions = mockPredictions
        self.mockLogs = mockLogs
        self.forcedError = forcedError
    }

    public func fetchStatus() async throws -> MinerStatus {
        try await simulateLatency()
        if let forcedError { throw forcedError }
        return mockStatus
    }

    public func fetchPredictions(limit: Int = 50) async throws -> [PredictionItem] {
        try await simulateLatency()
        if let forcedError { throw forcedError }
        return Array(mockPredictions.prefix(max(0, limit)))
    }

    public func fetchLogs(lines: Int = 200) async throws -> [LogEntry] {
        try await simulateLatency()
        if let forcedError { throw forcedError }
        return Array(mockLogs.suffix(max(0, lines)))
    }

    private func simulateLatency() async throws {
        if simulatedDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: simulatedDelayNanoseconds)
        }
    }

    public static var defaultStatus: MinerStatus {
        MinerStatus(
            isOnline: true,
            uptimeSeconds: 389_880, // 4d 12h 18m
            totalPredictions: 148,
            brierScore: 0.1842,
            subnetRank: 17,
            minerUID: 42,
            updatedAt: Date()
        )
    }

    public static var defaultPredictions: [PredictionItem] {
        let now = Date()
        return [
            PredictionItem(
                id: "sn6-2026-001",
                question: "Will the Federal Reserve cut interest rates at the December FOMC meeting?",
                probability: 0.74,
                status: .pending,
                actualOutcome: nil,
                createdAt: now.addingTimeInterval(-3_600 * 3)
            ),
            PredictionItem(
                id: "sn6-2026-002",
                question: "Will Bitcoin close above $120,000 before January 1, 2027?",
                probability: 0.42,
                status: .pending,
                actualOutcome: nil,
                createdAt: now.addingTimeInterval(-3_600 * 8)
            ),
            PredictionItem(
                id: "sn6-2026-003",
                question: "Will Bittensor TAO daily volume exceed $500M this week?",
                probability: 0.61,
                status: .pending,
                actualOutcome: nil,
                createdAt: now.addingTimeInterval(-3_600 * 14)
            ),
            PredictionItem(
                id: "sn6-2026-004",
                question: "Will US November CPI YoY print below 2.7%?",
                probability: 0.81,
                status: .resolved,
                actualOutcome: true,
                createdAt: now.addingTimeInterval(-86_400 * 5),
                resolvedAt: now.addingTimeInterval(-86_400 * 1)
            ),
            PredictionItem(
                id: "sn6-2026-005",
                question: "Will crude oil (WTI) trade above $90/barrel before end of November?",
                probability: 0.14,
                status: .resolved,
                actualOutcome: false,
                createdAt: now.addingTimeInterval(-86_400 * 7),
                resolvedAt: now.addingTimeInterval(-86_400 * 2)
            ),
            PredictionItem(
                id: "sn6-2026-006",
                question: "Will ECB hold deposit rate unchanged in the latest policy announcement?",
                probability: 0.68,
                status: .resolved,
                actualOutcome: true,
                createdAt: now.addingTimeInterval(-86_400 * 9),
                resolvedAt: now.addingTimeInterval(-86_400 * 3)
            ),
            PredictionItem(
                id: "sn6-2026-007",
                question: "Will SpaceX complete Starship orbital refueling demo before December?",
                probability: 0.28,
                status: .resolved,
                actualOutcome: false,
                createdAt: now.addingTimeInterval(-86_400 * 12),
                resolvedAt: now.addingTimeInterval(-86_400 * 4)
            ),
            PredictionItem(
                id: "sn6-2026-008",
                question: "Will Ethereum ETH/BTC ratio close above 0.050 in November?",
                probability: 0.56,
                status: .resolved,
                actualOutcome: false,
                createdAt: now.addingTimeInterval(-86_400 * 14),
                resolvedAt: now.addingTimeInterval(-86_400 * 5)
            )
        ]
    }

    public static var defaultLogs: [LogEntry] {
        let now = Date()
        return [
            LogEntry(
                id: "log-1",
                timestamp: now.addingTimeInterval(-600),
                level: .info,
                message: "Miner started on Bittensor Subnet 6 (Numinous), UID=42, metagraph synced."
            ),
            LogEntry(
                id: "log-2",
                timestamp: now.addingTimeInterval(-540),
                level: .debug,
                message: "Loaded logistic calibrator params (alpha=0.84, beta=-0.03) from 64 resolved markets."
            ),
            LogEntry(
                id: "log-3",
                timestamp: now.addingTimeInterval(-480),
                level: .info,
                message: "Received synapse query id=sn6-2026-001 from validator 5F3sa...9xK2."
            ),
            LogEntry(
                id: "log-4",
                timestamp: now.addingTimeInterval(-465),
                level: .info,
                message: "Retrieved 7 articles via news pipeline; date-filter passed (0 leaked future articles)."
            ),
            LogEntry(
                id: "log-5",
                timestamp: now.addingTimeInterval(-450),
                level: .info,
                message: "Submitted calibrated probability p=0.740 (clamped [0.03, 0.97]) in 2.4s."
            ),
            LogEntry(
                id: "log-6",
                timestamp: now.addingTimeInterval(-310),
                level: .warning,
                message: "Google News RSS returned HTTP 429; backed off 3.0s and served cached context."
            ),
            LogEntry(
                id: "log-7",
                timestamp: now.addingTimeInterval(-190),
                level: .info,
                message: "Epoch checkpoint: Brier=0.1842, Rank=#17/256, TotalPredictions=148."
            ),
            LogEntry(
                id: "log-8",
                timestamp: now.addingTimeInterval(-95),
                level: .error,
                message: "Transient timeout querying secondary RPC node; failed over to primary subtensor endpoint."
            ),
            LogEntry(
                id: "log-9",
                timestamp: now.addingTimeInterval(-25),
                level: .info,
                message: "Health check OK: API server listening on :8443, miner process active."
            )
        ]
    }
}
