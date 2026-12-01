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
        XCTAssertEqual(try XCTUnwrap(status.brierScore), 0.1925, accuracy: 1e-6)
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
        XCTAssertEqual(try XCTUnwrap(response.predictions[2].probability), 1.0, accuracy: 1e-9)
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

    func testMinerStatusHandlesNullAndMissingFieldsWithNAFormatting() throws {
        let nullFieldsJSON = """
        {
          "is_online": true,
          "uptime_seconds": null,
          "total_predictions": null,
          "brier_score": null,
          "subnet_rank": null,
          "miner_uid": null,
          "netuid": null,
          "updated_at": null
        }
        """.data(using: .utf8)!

        let nullStatus = try JSONDecoder().decode(MinerStatus.self, from: nullFieldsJSON)
        XCTAssertTrue(nullStatus.isOnline)
        XCTAssertNil(nullStatus.uptimeSeconds)
        XCTAssertEqual(nullStatus.formattedUptime, "N/A")
        XCTAssertNil(nullStatus.totalPredictions)
        XCTAssertEqual(nullStatus.formattedTotalPredictions, "N/A")
        XCTAssertNil(nullStatus.brierScore)
        XCTAssertEqual(nullStatus.formattedBrierScore, "N/A")
        XCTAssertFalse(nullStatus.beatsBaseline5050)
        XCTAssertNil(nullStatus.subnetRank)
        XCTAssertEqual(nullStatus.formattedSubnetRank, "N/A")
        XCTAssertNil(nullStatus.minerUID)
        XCTAssertNil(nullStatus.netuid)
        XCTAssertNil(nullStatus.updatedAt)

        let minimalJSON = """
        {
          "is_online": true,
          "uptime_seconds": 3660.9,
          "netuid": 6
        }
        """.data(using: .utf8)!

        let minimalStatus = try JSONDecoder().decode(MinerStatus.self, from: minimalJSON)
        XCTAssertEqual(minimalStatus.uptimeSeconds, 3660)
        XCTAssertEqual(minimalStatus.formattedUptime, "1h 1m")
        XCTAssertEqual(minimalStatus.netuid, 6)
        XCTAssertEqual(minimalStatus.formattedTotalPredictions, "N/A")
        XCTAssertEqual(minimalStatus.formattedBrierScore, "N/A")
        XCTAssertEqual(minimalStatus.formattedSubnetRank, "N/A")
    }

    func testPredictionsAndLogsHandleNullFieldsAndSpaceSeparatedTimestamps() throws {
        let nullListPredictions = """
        { "predictions": null }
        """.data(using: .utf8)!
        let emptyPredictions = try JSONDecoder().decode(PredictionsResponse.self, from: nullListPredictions)
        XCTAssertTrue(emptyPredictions.predictions.isEmpty)

        let nullItemPredictions = """
        {
          "predictions": [
            {
              "id": null,
              "question": null,
              "probability": null,
              "status": null,
              "actual_outcome": null,
              "created_at": null,
              "resolved_at": null
            }
          ]
        }
        """.data(using: .utf8)!
        let decodedNullItems = try JSONDecoder().decode(PredictionsResponse.self, from: nullItemPredictions)
        XCTAssertEqual(decodedNullItems.predictions.count, 1)
        let item = decodedNullItems.predictions[0]
        XCTAssertFalse(item.id.isEmpty)
        XCTAssertEqual(item.question, "N/A")
        XCTAssertNil(item.probability)
        XCTAssertEqual(item.formattedProbability, "N/A")
        XCTAssertEqual(item.status, .pending)
        XCTAssertNil(item.actualOutcome)
        XCTAssertNil(item.itemBrierError)

        let nullLinesLogs = """
        { "lines": null }
        """.data(using: .utf8)!
        XCTAssertTrue(try JSONDecoder().decode(LogsResponse.self, from: nullLinesLogs).entries.isEmpty)

        let nullEntryLogs = """
        {
          "entries": [
            { "id": null, "timestamp": null, "level": null, "message": null }
          ]
        }
        """.data(using: .utf8)!
        let decodedEntries = try JSONDecoder().decode(LogsResponse.self, from: nullEntryLogs).entries
        XCTAssertEqual(decodedEntries.count, 1)
        XCTAssertEqual(decodedEntries[0].level, .info)
        XCTAssertEqual(decodedEntries[0].message, "N/A")
        XCTAssertNil(decodedEntries[0].timestamp)

        let spaceTimestampLogs = """
        {
          "lines": [
            "2026-11-30 23:41:12 [INFO] Syncing SN6 metagraph — rank #17"
          ]
        }
        """.data(using: .utf8)!
        let parsedSpaceLogs = try JSONDecoder().decode(LogsResponse.self, from: spaceTimestampLogs).entries
        XCTAssertEqual(parsedSpaceLogs.count, 1)
        XCTAssertNotNil(parsedSpaceLogs[0].timestamp)
        XCTAssertEqual(parsedSpaceLogs[0].level, .info)
        XCTAssertEqual(parsedSpaceLogs[0].message, "Syncing SN6 metagraph — rank #17")
    }

    func testLiveAPIClientRejectsHTTPAndRedactsTokenFromDescriptionsAndErrors() async {
        let secretToken = "sn6-ultra-secret-token-999"
        let transport = StubHTTPTransport { request in
            let payload = """
            { "detail": "Upstream error echoing \(secretToken)" }
            """.data(using: .utf8)!
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (payload, response)
        }

        let httpClient = LiveAPIClient(
            baseURLString: "http://vps.example.com",
            token: secretToken,
            transport: transport
        )
        do {
            _ = try await httpClient.fetchStatus()
            XCTFail("Expected insecureBaseURL error for HTTP URL")
        } catch let error as APIError {
            XCTAssertEqual(error, .insecureBaseURL("http://vps.example.com"))
            XCTAssertFalse(error.localizedDescription.contains(secretToken))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(transport.allRequests().isEmpty)

        // Ensure client string representations never leak the Bearer token
        XCTAssertFalse(String(describing: httpClient).contains(secretToken))
        XCTAssertFalse(String(reflecting: httpClient).contains(secretToken))

        // Ensure server errors never echo the Bearer token back into UI error strings
        let httpsClient = LiveAPIClient(
            baseURLString: "https://vps.example.com",
            token: secretToken,
            transport: transport
        )
        do {
            _ = try await httpsClient.fetchStatus()
            XCTFail("Expected serverError")
        } catch let error as APIError {
            XCTAssertFalse(error.localizedDescription.contains(secretToken))
            XCTAssertTrue(error.localizedDescription.contains("[REDACTED]"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
