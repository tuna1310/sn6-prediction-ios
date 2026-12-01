# SN6 Monitor (iOS)

Native iOS 16+ monitoring client (**Swift + SwiftUI**, MVVM) for a **Bittensor Subnet 6 (Numinous)** miner running on a remote VPS.

> **Architecture note:** This app is strictly a monitoring client. It does **not** run a Bittensor miner on the phone — the miner runs on your VPS and exposes a read-only REST JSON API.

---

## Features

- **Dashboard:** Online/offline status, formatted uptime, total predictions submitted, current Brier Score (with `0.2500` 50/50 baseline check), and subnet rank.
- **Predictions:** List of Yes/No forecast questions with agent probability (`0.00–1.00`), `pending`/`resolved` status, actual outcome (`Yes`/`No`), per-item Brier error, search, and status filter.
- **Logs:** Recent miner logs (`GET /logs?lines=200`) with level badges (`DEBUG`/`INFO`/`WARN`/`ERROR`), search/level filtering, and **pull-to-refresh**.
- **Settings:** VPS API base URL (**HTTPS required** when `Use mock data` is turned off, with inline warning if `http://` is entered), Bearer API token stored **only in Apple Keychain** (never `UserDefaults`, never logged, never hardcoded), **"Use mock data"** toggle (**enabled by default**), configurable Brier alert thresholds, and a **Test Connection** button.
- **Local Notifications:** Alerts via `UNUserNotificationCenter` when the miner transitions to **offline**, when Brier Score worsens by `>= 0.05` (configurable) compared to the previous reading, or when Brier Score exceeds `0.25` (configurable). Supports best-effort background checks via `BGAppRefreshTask` (subject to iOS scheduling — not 24/7 realtime push).
- **UX & Dark Mode:** Native Light/Dark mode support and dedicated loading / empty / error states on every screen.

---

## Opening & Running in Xcode

### Requirements
- macOS with **Xcode 15 or Xcode 16+**
- iOS **16.0+** Simulator (or physical iPhone)

### Steps
1. Open `SN6Monitor.xcodeproj` directly in Xcode.
2. Select scheme **`SN6Monitor`** and an iPhone Simulator (e.g., *iPhone 16* or *iPhone 15*).
3. Press **`Cmd + R`** to build and run.
   - By default, **`Use mock data`** is enabled so Dashboard, Predictions, and Logs populate immediately without a VPS server.
4. Press **`Cmd + U`** to run the `SN6MonitorTests` unit test suite (JSON parsing, `LiveAPIClient` headers/errors, ViewModels, Keychain isolation, and alert logic).

### Connecting to Your VPS Server
1. Open the **Settings** tab in the app.
2. Turn **off** `Use mock data`.
3. Enter your VPS API base URL (e.g., `https://miner.yourdomain.com`).
4. Enter your VPS Bearer API token and tap **Save Settings** (stored securely in Apple Keychain).
5. Tap **Test Connection** to verify `/status` responds with HTTP `200`.

---

## Expected VPS REST API Contract

All endpoints require:
```http
Accept: application/json
Authorization: Bearer <token>
```

### 1. `GET /status`
```json
{
  "is_online": true,
  "uptime_seconds": 389880,
  "total_predictions": 148,
  "brier_score": 0.1842,
  "subnet_rank": 17,
  "miner_uid": 42,
  "netuid": 6,
  "updated_at": "2026-12-01T00:00:00Z"
}
```
*(Fields `uptime_seconds`, `total_predictions`, `brier_score`, `subnet_rank`, `miner_uid`, `netuid`, and `updated_at` may be `null` or omitted; missing values display as `N/A` in the UI.)*

### 2. `GET /predictions?limit=50`
```json
{
  "predictions": [
    {
      "id": "sn6-2026-001",
      "question": "Will the Federal Reserve cut interest rates at the December FOMC meeting?",
      "probability": 0.74,
      "status": "pending",
      "actual_outcome": null,
      "created_at": "2026-12-01T00:00:00Z",
      "resolved_at": null
    },
    {
      "id": "sn6-2026-004",
      "question": "Will US November CPI YoY print below 2.7%?",
      "probability": 0.81,
      "status": "resolved",
      "actual_outcome": true,
      "created_at": "2026-11-26T00:00:00Z",
      "resolved_at": "2026-11-30T00:00:00Z"
    }
  ]
}
```
*(Also accepts a top-level JSON array `[...]`, and `actual_outcome` as `true`/`false`, `1`/`0`, `"yes"`/`"no"`, or `null`.)*

### 3. `GET /logs?lines=200`
Structured `entries` format:
```json
{
  "entries": [
    {
      "id": "log-1",
      "timestamp": "2026-12-01T00:00:01Z",
      "level": "INFO",
      "message": "Miner heartbeat OK (uid=42, rank=17)"
    }
  ]
}
```
Or plain string `lines` format:
```json
{
  "lines": [
    "2026-12-01T00:00:01Z [INFO] Miner heartbeat OK (uid=42, rank=17)",
    "2026-12-01T00:00:15Z [WARN] Google News RSS rate limited, retrying in 2s"
  ]
}
```

---

## CI / GitHub Actions

`.github/workflows/ios.yml` runs on `macos-latest` on every `push` and `pull_request` to `main`:
- Selects Xcode and an available iPhone Simulator.
- Runs `xcodebuild build test` with `CODE_SIGNING_ALLOWED=NO` (no Apple signing certificate required).
- Builds an unsigned Release device bundle (`-sdk iphoneos`, `CODE_SIGNING_ALLOWED=NO`) and packages `SN6Monitor-unsigned.ipa` (`Payload/SN6Monitor.app`).
- Uploads three GitHub Actions artifacts:
  - `SN6Monitor-unsigned-ipa` (`SN6Monitor-unsigned.ipa` — can be self-signed & sideloaded onto a personal iPhone with **Sideloadly**, **AltStore**, or **SideStore**; free Apple ID signatures renew every 7 days)
  - `SN6Monitor-Simulator-App` (`SN6Monitor.app` for iPhone Simulator)
  - `SN6Monitor-TestResults` (`TestResults.xcresult`)

### Exporting Signed IPA / TestFlight (Not Included Yet)
> **Note:** To export a signed `.ipa` for direct installation without sideloading or uploading to **TestFlight / App Store Connect**, you need:
> - An active **Apple Developer Program** account
> - A **Distribution Certificate (`.p12`)** and its password
> - An **App Store / Ad Hoc Provisioning Profile (`.mobileprovision`)**
> - Store these credentials securely in **GitHub Secrets** (plus App Store Connect API key if uploading to TestFlight).
>
> That signed/TestFlight release job is intentionally omitted from `.github/workflows/ios.yml` and should only be added when explicitly requested.
