import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(HealthKitService.self) private var healthKitService
    @Environment(\.modelContext) private var modelContext
    @Query private var records: [SleepRecord]
    @AppStorage("openai_api_key_present") private var hasAPIKey: Bool = false
    @AppStorage("sleep_goal_minutes") private var sleepGoalMinutes: Double = 450  // 7h 30m

    @State private var apiKey = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var showDeleteConfirmation = false

    private var goalHours: Int { Int(sleepGoalMinutes) / 60 }
    private var goalMins: Int { Int(sleepGoalMinutes) % 60 }

    var body: some View {
        NavigationStack {
            Form {
                // MARK: Sleep Goal
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Sleep Goal", systemImage: "target")
                            Spacer()
                            Text("\(goalHours)h \(goalMins)m")
                                .font(.headline)
                                .foregroundStyle(.tint)
                        }

                        Slider(value: $sleepGoalMinutes, in: 300...600, step: 15) {
                            Text("Goal")
                        } minimumValueLabel: {
                            Text("5h").font(.caption).foregroundStyle(.secondary)
                        } maximumValueLabel: {
                            Text("10h").font(.caption).foregroundStyle(.secondary)
                        }
                        .tint(.indigo)

                        Text("Recommended: 7–9 hours for adults")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Sleep Goal")
                }

                // MARK: OpenAI
                Section("AI Analysis") {
                    SecureField("OpenAI API Key (sk-...)", text: $apiKey)
                        .textContentType(.none)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    Button("Save API Key") {
                        do {
                            try APIKeyStore.save(apiKey)
                            hasAPIKey = !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            alertMessage = hasAPIKey ? "API key saved securely on this device." : "Enter a key first."
                            showAlert = true
                        } catch {
                            alertMessage = error.localizedDescription
                            showAlert = true
                        }
                    }
                    .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if hasAPIKey {
                        Label("Key saved", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                        Button("Remove Saved Key", role: .destructive) {
                            do {
                                try APIKeyStore.delete()
                                apiKey = ""
                                hasAPIKey = false
                            } catch {
                                alertMessage = error.localizedDescription
                                showAlert = true
                            }
                        }
                    }
                }

                // MARK: HealthKit
                Section("HealthKit") {
                    LabeledContent("Status", value: healthKitService.authorizationStatus)

                    Button("Request Authorization") {
                        Task {
                            do {
                                try await healthKitService.requestAuthorization()
                            } catch {
                                alertMessage = error.localizedDescription
                                showAlert = true
                            }
                        }
                    }
                }

                Section("Privacy") {
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("Health Data & Privacy", systemImage: "hand.raised")
                    }

                    Button("Delete All Sleep Data", role: .destructive) {
                        showDeleteConfirmation = true
                    }
                    .disabled(records.isEmpty)
                }

                // MARK: About
                Section("About") {
                    LabeledContent("Version", value: "1.0")
                    LabeledContent("AI Model", value: "gpt-4o-mini")
                }
            }
            .task {
                apiKey = APIKeyStore.read() ?? ""
                hasAPIKey = !apiKey.isEmpty
            }
            .navigationTitle("Settings")
            .alert("Error", isPresented: $showAlert) {
                Button("OK") {}
            } message: {
                Text(alertMessage)
            }
            .confirmationDialog("Delete all sleep records stored in SleepTracker?",
                                isPresented: $showDeleteConfirmation,
                                titleVisibility: .visible) {
                Button("Delete All Sleep Data", role: .destructive) {
                    for record in records { modelContext.delete(record) }
                    do {
                        try modelContext.save()
                    } catch {
                        alertMessage = error.localizedDescription
                        showAlert = true
                    }
                }
            } message: {
                Text("This removes SleepTracker’s local sleep records and check-ins. It does not delete data from Apple Health or OpenAI.")
            }
        }
    }
}

#Preview {
    SettingsView()
        .environment(HealthKitService())
}
