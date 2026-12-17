import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Today", systemImage: "bed.double") {
                TodayView()
            }
            Tab("History", systemImage: "clock") {
                HistoryView()
            }
            Tab("Stats", systemImage: "chart.bar") {
                StatsView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: SleepRecord.self, inMemory: true)
        .environment(HealthKitService())
}
