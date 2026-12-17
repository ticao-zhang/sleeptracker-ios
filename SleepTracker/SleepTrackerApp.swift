import SwiftUI
import SwiftData
import HealthKit

@main
struct SleepTrackerApp: App {
    @State private var healthKitService = HealthKitService()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([SleepRecord.self])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(healthKitService)
                .task {
                    await setupBackgroundSync()
                }
        }
        .modelContainer(sharedModelContainer)
    }

    // MARK: - Background Sync Setup

    private func setupBackgroundSync() async {
        // Request authorization first (no-op if already granted)
        try? await healthKitService.requestAuthorization()

        // Wire up the callback: when HealthKit notifies us, fetch & save
        healthKitService.onBackgroundUpdate = {
            await persistLatestSleep()
        }

        // Start observing — safe to call multiple times
        healthKitService.enableBackgroundSync()
    }

    /// Fetches the most recent 14 nights from HealthKit and upserts into SwiftData.
    @MainActor
    private func persistLatestSleep() async {
        let context = sharedModelContainer.mainContext
        let calendar = Calendar.current

        guard let allSleepData = try? await healthKitService.fetchRecentSleep(days: 14),
              !allSleepData.isEmpty else { return }

        let existing = (try? context.fetch(FetchDescriptor<SleepRecord>())) ?? []

        for data in allSleepData {
            let nightDay = calendar.startOfDay(for: data.nightDate)
            let match = existing.first { calendar.startOfDay(for: $0.date) == nightDay }

            if let record = match {
                record.totalSleep    = data.totalSleep
                record.deepSleep     = data.deepSleep
                record.remSleep      = data.remSleep
                record.awakeCount    = data.awakeCount
                record.bedTime       = data.bedTime
                record.wakeTime      = data.wakeTime
            } else {
                let record = SleepRecord(
                    date: data.nightDate,
                    totalSleep: data.totalSleep,
                    deepSleep: data.deepSleep,
                    remSleep: data.remSleep,
                    awakeCount: data.awakeCount,
                    bedTime: data.bedTime,
                    wakeTime: data.wakeTime,
                    consistencyScore: 0
                )
                context.insert(record)
            }
        }

        try? context.save()
    }
}
