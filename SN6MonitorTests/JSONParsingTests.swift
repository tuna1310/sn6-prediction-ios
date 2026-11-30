import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SN6Monitor

final class JSONParsingTests: XCTestCase {
    func testMinerStatusDecodesSnakeCaseJSON() throws {
        let json = """
        {
          "is_online": true,
          "uptime_seconds": 90061,
          "total_predictions": 215,
          "brier_score": 0.1925,
          "subnet_rank": 12,
          "miner_uid": 77,
          "updated_at": "2026-12-01T00:00:00Z"
        }
        """.data(using: .utf8)!

        let status = try JSONDecoder().decode(MinerStatus.self, from: json)
        XCTAssertTrue(status.isOnline)
        XCTAssertEqual(status.uptimeSeconds, 90061)
        XCTAssertEqual(status.formattedUptime, "1d 1h 1m")
        XCTAssertEqual(status.totalPredictions, 215)
        XCTAssertEqual(status.brierScore, 0.1925, accuracy: 1e-6)
        XCTAssertEqual(status.subnetRank, 12)
        XCTAssertEqual(status.minerUID, 77)
        XCTAssertNotNil(status.updatedAt)
        XCTAssertTrue(status.beatsBaseline5050)
    }

    func testPredictionsResponseDecodesWrapperAndOutcomeVariants() throws {
        let json = """
        {
          "predictions": [
            {
              "id": "p1",
              "question": "Will event A happen?",
              "probability": 0.78,
              "status": "resolved",
              "actual_outcome": true
            },
            {
              "id": 2,
              "question": "Will event B happen?",
              "probability": 0.25,
              "status": "resolved",
              "actual_outcome": "no"
            },
            {
              "id": "p3",
              "question": "Will event C happen?",
              "probability": 1.4,
              "status": "pending",
              "actual_outcome": null
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(PredictionsResponse.self, from: json)
        XCTAssertEqual(response.predictions.count, 3)
        XCTAssertEqual(response.predictions[0].actualOutcome, true)
        XCTAssertEqual(response.predictions[0].outcomeLabel, "Yes")
        XCTAssertEqual(response.predictions[0].itemBrierError ?? -1, 0.0484, accuracy: 1e-4)

        XCTAssertEqual(response.predictions[1].id, "2")
        XCTAssertEqual(response.predictions[1].actualOutcome, false)
        XCTAssertEqual(response.predictions[1].outcomeLabel, "No")

        XCTAssertEqual(response.predictions[2].status, .pending)
        XCTAssertNil(response.predictions[2].actualOutcome)
        XCTAssertEqual(response.predictions[2].probability, 1.0, accuracy: 1e-9)
    }

    func testLogsResponseDecodesStructuredEntriesAndPlainLines() throws {
        let entriesJSON = """
        {
          "entries": [
            {
              "id": "l1",
              "timestamp": "2026-12-01T00:10:00Z",
              "level": "ERROR",
              "message": "RPC connection reset"
            }
          ]
        }
        """.data(using: .utf8)!

        let structured = try JSONDecoder().decode(LogsResponse.self, from: entriesJSON)
        XCTAssertEqual(structured.entries.count, 1)
        XCTAssertEqual(structured.entries[0].level, .error)
        XCTAssertEqual(structured.entries[0].message, "RPC connection reset")
        XCTAssertNotNil(structured.entries[0].timestamp)

        let linesJSON = """
        {
          "lines": [
            "2026-12-01T00:11:00Z [WARN] Rate limit hit on RSS feed",
            "2026-12-01T00:12:00Z [INFO] Submitted prediction p=0.62"
          ]
        }
        """.data(using: .utf8)!

        let parsedLines = try JSONDecoder().decode(LogsResponse.self, from: linesJSON)
        XCTAssertEqual(parsedLines.entries.count, 2)
        XCTAssertEqual(parsedLines.entries[0].level, .warning)
        XCTAssertEqual(parsedLines.entries[0].message, "Rate limit hit on RSS feed")
        XCTAssertEqual(parsedLines.entries[1].level, .info)
    }

    func testLiveAPIClientSendsBearerHeaderAndExpectedEndpoints() async throws {
        let statusPayload = """
        {
          "is_online": true,
          "uptime_seconds": 3600,
          "total_predictions": 50,
          "brier_score": 0.19,
          "subnet_rank": 9
        }
        """.data(using: .utf8)!

        let predictionsPayload = """
        {
          "predictions": [
            {
              "id": "q-1",
              "question": "Test question?",
              "probability": 0.65,
              "status": "pending",
              "actual_outcome": null
            }
          ]
        }
        """.data(using: .utf8)!

        let logsPayload = """
        {
          "lines": ["2026-12-01T00:00:00Z [INFO] Heartbeat OK"]
        }
        """.data(using: .utf8)!

        let transport = StubHTTPTransport { request in
            let url = request.url!
            let payload: Data
            if url.path.hasSuffix("/status") {
                payload = statusPayload
            } else if url.path.hasSuffix("/predictions") {
                payload = predictionsPayload
            } else {
                payload = logsPayload
            }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (payload, response)
        }

        let client = LiveAPIClient(
            baseURLString: "https://vps.sn6.example.com",
            token: "secret-bearer-token-123",
            transport: transport
        )

        let status = try await client.fetchStatus()
        let predictions = try await client.fetchPredictions(limit: 50)
        let logs = try await client.fetchLogs(lines: 200)

        XCTAssertEqual(status.subnetRank, 9)
        XCTAssertEqual(predictions.count, 1)
        XCTAssertEqual(logs.count, 1)

        let requests = transport.allRequests()
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests[0].url?.absoluteString, "https://vps.sn6.example.com/status")
        XCTAssertEqual(requests[1].url?.absoluteString, "https://vps.sn6.example.com/predictions?limit=50")
        XCTAssertEqual(requests[2].url?.absoluteString, "https://vps.sn6.example.com/logs?lines=200")
        for req in requests {
            XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer secret-bearer-token-123")
        }
    }

    func testLiveAPIClientMapsUnauthorizedAndMissingToken() async {
        let transport401 = StubHTTPTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }
        let client401 = LiveAPIClient(baseURLString: "https://vps.example.com", token: "bad", transport: transport401)
        do {
            _ = try await client401.fetchStatus()
            XCTFail("Expected unauthorized error")
        } catch let error as APIError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let clientNoToken = LiveAPIClient(baseURLString: "https://vps.example.com", token: "", transport: transport401)
        do {
            _ = try await clientNoToken.fetchStatus()
            XCTFail("Expected missingToken error")
        } catch let error as APIError {
            XCTAssertEqual(error, .missingToken)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
