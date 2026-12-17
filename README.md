# SleepTracker

An iOS sleep journal built with SwiftUI, SwiftData, HealthKit, and Swift Charts. It turns Apple Health sleep records into stage summaries, personal trends, and two transparent on-device forecasts.

## Features

- Imports sleep duration, Deep, REM, Core/other, awakenings, and bed/wake times from Apple Health.
- Shows a daily stage breakdown, a 7-day history, and sleep duration and stage charts.
- Forecasts sleep duration with a local ridge regression model when rolling historical validation beats a 7-day-average baseline.
- Collects an optional 1–5 morning restedness check-in and learns a personal quality forecast from the user's own ratings.
- Shows rolling holdout MAE beside the simple baseline; falls back to the recent personal average when the model has not earned its place.
- Offers optional OpenAI analysis only after a confirmation for each night. The API key is stored in Keychain.

## Personal quality model

The quality target is the user's own morning restedness rating, not a clinical label. For each rated night, the model uses up to seven preceding nights of duration, stage proportions, awakenings, bedtime, variability, and weekday/weekend pattern. It standardizes features from earlier training examples and fits ridge regression locally on the iPhone.

Evaluation follows time order: every historical prediction is trained only on earlier ratings. The app compares the model with a rolling 7-day rating average and uses ridge regression only after at least 7 holdout forecasts with lower mean absolute error. It needs roughly 35 rated nights plus sufficiently complete sleep history to reach that evaluation; until then, it shows a personal-average estimate when enough recent ratings exist. This is an experimental self-report estimate, not a medical assessment.

The duration model uses prior sleep duration, bedtime, awakenings, variability, and weekend status. It also uses rolling-origin holdouts and falls back to the 7-day duration average unless it outperforms that baseline. Both models process data on device; they do not upload sleep records.

## Privacy

Sleep records and restedness ratings are stored locally with SwiftData. The app reads sleep analysis from HealthKit and does not request permission to write Health data. The optional OpenAI action sends one selected night's date, sleep and stage durations, awakenings, bed/wake times, and sleep goal to OpenAI after the user confirms. OpenAI processes that request under its own terms. No API key or personal sleep dataset belongs in this repository.

## Build

1. Open `SleepTracker.xcodeproj` in Xcode 26 or newer.
2. Select the `SleepTracker` scheme and choose an iOS 18 or newer simulator, or a signed iPhone for HealthKit data.
3. For a device build, select your Apple Developer team in Signing & Capabilities. The HealthKit capability and read usage description are configured in the project.
4. Run the app, grant Health access, and sync sleep records. Add a restedness rating after each night to build the quality model.

Simulator builds can show the interface, but real HealthKit sleep data requires a supported physical device and data in Apple Health.

## Project layout

- `SleepTracker/Models` — SwiftData sleep record.
- `SleepTracker/Services` — HealthKit sync, Keychain storage, OpenAI opt-in analysis, and local forecasting models.
- `SleepTracker/Views` — daily sleep, history, charts, settings, and check-in UI.
- `Tests/main.swift` — existing synthetic checks for the duration-forecast calculations.

See [PRIVACY.md](PRIVACY.md) for the current data-handling summary. Before App Store submission, host this policy at a public URL and enter that URL and the matching privacy details in App Store Connect.
