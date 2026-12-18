# SleepTracker project status

**Next step** — Run the app on a physical iPhone from the new Mac. Verify
HealthKit import and persistence before adding new measurements.

The last verified app revision is [`9ab5362`](https://github.com/ticao-zhang/sleeptracker-ios/commit/9ab5362a40a7efe61c6f1ad023168cc6385e1060)
on `main`. Use [AGENTS.md](AGENTS.md) for the code map and build commands.

## Verification

| Check | Result |
| --- | --- |
| Clean clone and unsigned simulator build | Passed with Xcode 27.3. |
| Synthetic duration tests in `Tests/main.swift` | Passed. Accuracy on real sleep records remains unevaluated. |
| Local device archive | Created on the previous Mac. Archives and signing credentials stay outside Git. |
| Physical iPhone | Pending. Pairing was unresolved on the previous Mac. Installation, launch and live HealthKit sync remain unverified. |
| TestFlight | Pending. No confirmed upload or distributed build. |

## What works in the code

- **Sleep journal.** Today and History show nightly records. Stats charts
  trends. Manual sync queries up to 365 nights. Background sync refreshes
  14 nights. SwiftData stores records by wake date, including optional morning
  ratings.
- **Stage summaries.** The app aggregates HealthKit samples from 6 p.m. to
  noon the following day. It reports Deep, REM and Core/other. The last bucket
  combines Core and unspecified sleep. Each recorded awake segment adds one
  to the wake count. Several segments may represent a single awakening.
- **Optional 100-point score.** After confirmation, OpenAI analyzes one night
  using duration relative to the goal (40 points), deep sleep share (30) and
  continuity (30). The app stores the API key in Keychain. This score is
  separate from the user's morning rating.

## Multivariate time series

The on-device quality model estimates the next morning's self-reported
restedness on a 1–5 scale. It considers up to 90 days of history and uses nine
features.

| Signal | Features |
| --- | --- |
| Sleep duration | Mean, most recent value and standard deviation |
| Sleep stages | Mean Deep fraction and mean REM fraction |
| Awake segments | Mean count per night |
| Bedtime | Mean and standard deviation |
| Target day | Weekend flag |

The seven-day window needs at least four valid nights including the preceding
night. Walk-forward evaluation starts after 21 eligible training examples.
Each step standardizes features and fits ridge regression using prior examples.
The baseline averages the previous seven days of ratings and requires at
least two ratings. The app uses the model only if its mean absolute error
is lower than the baseline's over 7–28 holdouts and input features are
available. Otherwise it shows the baseline when available.

A separate sleep-duration forecast still exists in `SleepForecast.swift` and
`ForecastCard.swift`. Further duration prediction work is out of scope for
the current roadmap. Retain measured sleep duration for summaries and features.

## Next steps on the new Mac

1. Open the cloned repository folder in Codex and `SleepTracker.xcodeproj` in
   Xcode. Run the checks in [AGENTS.md](AGENTS.md). Select the intended team
   under Signing & Capabilities and verify automatic signing, the bundle ID
   and HealthKit capability. Check the device list with `xcrun devicectl list devices`.
2. Select the paired iPhone and run the `SleepTracker` scheme. Check empty
   data handling and import a night with permission. Record a morning rating,
   sync again and relaunch. Verify one record for that date and the same rating.
   Check background updates separately. Report outcomes without personal data.
3. Add synthetic tests for `SleepQualityForecast` covering missing ratings,
   duplicate dates, baseline fallback and time ordering. Changing a later
   rating must leave earlier predictions unchanged.
4. **Planned physiological scoring.** Heart rate, heart rate variability (HRV)
   and blood oxygen saturation (SpO₂) are not yet imported or scored. Request
   read access, align samples to each sleep interval and show missing data
   explicitly. Evaluate separate scores against personal historical baselines.
   Keep scoring local and describe it as a wellness feature.
5. **TestFlight.** Confirm distribution access and the matching App Store
   Connect app record. Check version and build number, create a fresh archive
   and follow Apple's [upload instructions](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/).
   After processing, use an [internal testing group](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
   and verify installation through TestFlight. Record the build number and
   result here.
