import SwiftUI
import SwiftData

// MARK: - History View

struct HistoryView: View {
    @Query(sort: \SleepRecord.date, order: .reverse) private var allRecords: [SleepRecord]

    private var recentRecords: [SleepRecord] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        return allRecords.filter { $0.date >= cutoff }
    }

    private var weekSections: [(title: String, records: [SleepRecord])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: recentRecords) { record in
            cal.dateInterval(of: .weekOfYear, for: record.date)?.start ?? record.date
        }
        return grouped
            .sorted { $0.key > $1.key }
            .map { (title: weekLabel(for: $0.key), records: $0.value.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if recentRecords.isEmpty {
                    ContentUnavailableView(
                        "No History",
                        systemImage: "clock",
                        description: Text("Sleep records will appear here after syncing")
                    )
                } else {
                    List {
                        ForEach(weekSections, id: \.title) { section in
                            Section {
                                ForEach(section.records) { record in
                                    NavigationLink(destination: HistoryDetailView(record: record)) {
                                        SleepHistoryRow(record: record)
                                    }
                                }
                            } header: {
                                Text(section.title)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("History")
        }
    }

    // MARK: - Week Label

    private func weekLabel(for weekStart: Date) -> String {
        let cal = Calendar.current
        let now = Date()
        if cal.isDate(weekStart, equalTo: now, toGranularity: .weekOfYear) {
            return "This Week"
        }
        if let lastWeek = cal.date(byAdding: .weekOfYear, value: -1, to: now),
           cal.isDate(weekStart, equalTo: lastWeek, toGranularity: .weekOfYear) {
            return "Last Week"
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d"
        let end = cal.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return "\(fmt.string(from: weekStart)) – \(fmt.string(from: end))"
    }
}

// MARK: - Sleep History Row

struct SleepHistoryRow: View {
    let record: SleepRecord

    private var quality: SleepQuality? {
        record.aiScore.map { SleepQuality.from(score: $0) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Left content — strict 4-line hierarchy
            VStack(alignment: .leading, spacing: 4) {
                // Line 1: Date
                Text(record.date.formatted(
                    .dateTime.weekday(.abbreviated).month(.abbreviated).day()
                ))
                .font(.subheadline.weight(.medium))

                // Line 2: Duration (hero element)
                Text(record.totalSleepFormatted)
                    .font(.title3.weight(.semibold))

                // Line 3: Key metrics
                Text("Deep \(record.deepSleepPercent)%  \u{00B7}  Awake \(record.awakeCount)\u{00D7}")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                // Line 4: Time range
                Text("\(record.bedTimeFormatted) – \(record.wakeTimeFormatted)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            // Right: score badge, aligned to top
            if let score = record.aiScore, let q = quality {
                Text("\(score)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(q.color)
                    .frame(width: 36, height: 36)
                    .background(q.color.opacity(0.12), in: Circle())
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Preview

#Preview("With Data") {
    let container = try! ModelContainer(for: SleepRecord.self, configurations: .init(isStoredInMemoryOnly: true))

    let cal = Calendar.current
    let sampleData: [(Int, Double, Double, Double, Int, Int, Int, Int?)] = [
        // daysBack, total, deep, rem, awake, bedH, bedM, score
        (0, 429, 47, 90, 12, 0, 21, 53),
        (1, 467, 112, 85, 3, 23, 42, 78),
        (2, 398, 95, 72, 5, 0, 35, 65),
        (3, 510, 130, 100, 1, 22, 50, 92),
        (4, 380, 60, 68, 8, 1, 15, 44),
        (7, 445, 105, 88, 2, 23, 15, 85),
        (8, 420, 88, 82, 4, 23, 55, 71),
        (9, 390, 70, 75, 6, 0, 45, 58),
    ]

    for item in sampleData {
        let date = cal.date(byAdding: .day, value: -item.0, to: Date())!
        let bed = cal.date(bySettingHour: item.5, minute: item.6, second: 0, of: date)!
        let wake = cal.date(byAdding: .minute, value: Int(item.1), to: bed)!
        let r = SleepRecord(
            date: date, totalSleep: item.1, deepSleep: item.2,
            remSleep: item.3, awakeCount: item.4,
            bedTime: bed, wakeTime: wake, consistencyScore: 20
        )
        r.aiScore = item.7
        container.mainContext.insert(r)
    }

    return NavigationStack { HistoryView() }
        .modelContainer(container)
}

#Preview("Empty") {
    HistoryView().modelContainer(for: SleepRecord.self, inMemory: true)
}
