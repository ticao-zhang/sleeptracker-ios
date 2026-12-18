# Working on SleepTracker

Start with [PROJECT_STATUS.md](PROJECT_STATUS.md) for the next task and the last
verified build. See [README.md](README.md) for setup and [PRIVACY.md](PRIVACY.md)
for the data flow. Run commands from the repository root, alongside
`SleepTracker.xcodeproj`. Check `git status --short --branch` before editing.

## Where to make changes

Paths below are relative to `SleepTracker/`. The app targets iOS 18 and uses
SwiftUI, SwiftData, HealthKit and Swift Charts.

| Area | Entry points | What to check |
| --- | --- | --- |
| Launch and navigation | `SleepTrackerApp.swift`, `ContentView.swift` | Model container, background updates and the four tabs |
| Health import | `Services/HealthKitService.swift`, `Models/SleepRecord.swift` | Night boundaries, units and optional fields |
| Sync and display | `Views/TodayView.swift`, `Views/HistoryDetailView.swift`, `Views/StatsView.swift` | Manual and background updates, stage totals and trends |
| Personal model | `Views/RestednessCheckInCard.swift`, `Services/SleepQualityForecast.swift` | Morning ratings, rolling features and validation |
| Optional analysis | `Services/OpenAIService.swift`, `Services/APIKeyStore.swift`, `Views/SettingsView.swift` | Per-night consent, payload and Keychain access |

## Development rules

- Keep HealthKit access read-only. Importing the same night twice should update
  one record for the wake date and preserve its morning rating. Check both
  `TodayView.syncFromHealthKit()` and `SleepTrackerApp.persistLatestSleep()`
  when adding fields. Preserve existing SwiftData stores during schema changes.
- Treat missing measurements as unknown. Use synthetic fixtures in tests.
  Keep health exports, credentials, signing assets and device identifiers out
  of commits, screenshots and logs.
- Keep model fitting and predictions on device. The optional OpenAI request
  requires confirmation for each night. Keep new physiological measurements
  out of that payload. Review the HealthKit usage string, entitlements,
  `PrivacyInfo.xcprivacy`, `Views/PrivacyPolicyView.swift` and the privacy
  policy whenever data access changes.
- Build features from information available at prediction time. Fit scaling
  and model parameters using earlier examples only. Compare predictions with
  the same baseline on the same held-out nights. Label synthetic results clearly.

## Reproducible checks

Build for the simulator without a signing identity. The destination is a
single quoted argument.

```sh
xcodebuild -quiet -project SleepTracker.xcodeproj -scheme SleepTracker \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Run the standalone Swift checks for the existing duration model.

```sh
mkdir -p build
swiftc -module-cache-path build/TestModuleCache \
  SleepTracker/Services/SleepForecast.swift Tests/main.swift \
  -o build/ForecastTests
./build/ForecastTests
```

These checks do not exercise the quality model, HealthKit or device signing.
For UI or import work, also check empty data, repeated sync and persistence
after relaunch. Record what actually ran and what remains unverified in
[PROJECT_STATUS.md](PROJECT_STATUS.md) when a milestone changes.
