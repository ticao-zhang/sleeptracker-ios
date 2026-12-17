# Privacy Policy

SleepTracker is a personal sleep journal. This policy describes the data handled by the app.

## Data read from Apple Health

With permission, SleepTracker reads sleep-analysis entries to show sleep duration, Deep, REM, Core/other, awake segments, and bed and wake times. SleepTracker does not write data to HealthKit.

## On-device data

Imported sleep records and optional morning restedness ratings are stored in the app's local SwiftData store. Forecasts are calculated on the device. The app does not run analytics or advertising SDKs.

You can remove SleepTracker's saved records and ratings from **Settings → Delete All Sleep Data**. This does not delete source records in Apple Health. You can revoke Health access in the Health app's data access settings; revoking access does not erase records already imported into SleepTracker.

## Optional OpenAI analysis

If you add your own OpenAI API key and confirm an analysis for a selected night, SleepTracker sends that night's date, sleep and stage durations, awake count, bed and wake times, and sleep goal to the OpenAI API. The request is handled under OpenAI's terms and may incur API charges. The app asks for confirmation before each request. The key is stored in the device Keychain and can be removed in Settings.

OpenAI states that API data is not used to train models by default. Its API abuse-monitoring logs may include request content and are generally retained for up to 30 days, subject to account controls and exceptions. See [OpenAI API data controls](https://developers.openai.com/api/docs/guides/your-data) for current details.

Deleting SleepTracker records or removing the key does not delete information already sent to OpenAI. Manage any such information under the relevant OpenAI account and terms.

## Intended use

Sleep summaries and forecasts are informational, use device-estimated sleep stages, and are not a medical assessment or a substitute for professional care.
