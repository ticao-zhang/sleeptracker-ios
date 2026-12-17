import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        Form {
            Section("Health data from Apple Health") {
                Text("SleepTracker reads sleep-analysis entries to display sleep duration, Deep, REM, Core/other, awake segments, and bed and wake times. It does not write to HealthKit.")
                Text("Imported records are stored in the app’s local SwiftData store. Forecasts and restedness check-ins are computed and stored on this device.")
            }

            Section("Optional OpenAI analysis") {
                Text("If you enter an API key and confirm an analysis for a specific night, SleepTracker sends that night’s date, sleep and stage durations, awake count, bed and wake times, and sleep goal to OpenAI’s API. The request is processed under OpenAI’s terms and may incur API charges.")
                Text("OpenAI says API data is not used to train models by default. API abuse-monitoring logs may include request content and are generally retained for up to 30 days, subject to account controls and exceptions.")
                Link("OpenAI API data controls", destination: URL(string: "https://developers.openai.com/api/docs/guides/your-data")!)
                Text("The API key is stored in this device’s Keychain. Remove it in Settings at any time, or cancel an analysis before sending.")
            }

            Section("Deletion and permissions") {
                Text("Use Settings → Delete All Sleep Data to remove imported records and check-ins from SleepTracker. This does not remove the source data from Apple Health or change any copy already sent to OpenAI.")
                Text("You can change SleepTracker’s Health access in the Health app’s data access settings. Removing access stops future reads; it does not delete existing SleepTracker records.")
            }

            Section("Use") {
                Text("Sleep summaries and forecasts are informational, use device-estimated sleep stages, and are not a medical assessment or a substitute for professional care.")
                Text("SleepTracker does not use advertising or analytics SDKs.")
            }
        }
        .navigationTitle("Health Data & Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { PrivacyPolicyView() }
}
