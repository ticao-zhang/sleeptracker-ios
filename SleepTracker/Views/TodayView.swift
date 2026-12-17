import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitService.self) private var healthKitService
    @Query(sort: \SleepRecord.date, order: .reverse) private var allRecords: [SleepRecord]

    @AppStorage("sleep_goal_minutes") private var sleepGoalMinutes: Double = 450
    @AppStorage("openai_api_key_present") private var hasAPIKey = false

    @State private var pendingAnalysis: SleepRecord?
    @State private var isSyncing = false
    @State private var analyzingDates: Set<Date> = []
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var showDatePicker = false
    // selectedDate is the source of truth for the header (non-optional for convenience)
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    // scrollID is the optional binding scrollPosition(id:) requires
    @State private var scrollID: Date? = Calendar.current.startOfDay(for: Date())
    // Stable cached array so the scroll view doesn't rebuild on every render
    @State private var cachedDates: [Date] = []

    private let syncDays = 365

    // MARK: - Helpers

    private func buildDates() -> [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let fallback = calendar.date(byAdding: .day, value: -30, to: today)!
        let earliest = allRecords.last.map { calendar.startOfDay(for: $0.date) } ?? fallback
        let startDate = min(earliest, fallback)
        var result: [Date] = []
        var cursor = startDate
        while cursor <= today {
            result.append(cursor)
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor)!
        }
        return result
    }

    private func record(for date: Date) -> SleepRecord? {
        let cal = Calendar.current
        return allRecords.first { cal.isDate($0.date, inSameDayAs: date) }
    }

    private var prevDate: Date? {
        guard let idx = cachedDates.firstIndex(of: selectedDate), idx > 0 else { return nil }
        return cachedDates[idx - 1]
    }

    private var nextDate: Date? {
        guard let idx = cachedDates.firstIndex(of: selectedDate),
              idx < cachedDates.count - 1 else { return nil }
        return cachedDates[idx + 1]
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                dateHeader

                // Native paging scroll — much smoother than TabView .page
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(cachedDates, id: \.self) { date in
                            dayPage(for: date)
                                .containerRelativeFrame(.horizontal)
                                .id(date)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $scrollID)
                .scrollIndicators(.hidden)
                // Keep selectedDate in sync with scroll
                .onChange(of: scrollID) { _, newID in
                    if let date = newID {
                        selectedDate = date
                    }
                }
            }
            .navigationTitle("Sleep")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { syncFromHealthKit() } label: {
                        if isSyncing { ProgressView() }
                        else { Image(systemName: "arrow.triangle.2.circlepath") }
                    }
                    .disabled(isSyncing)
                }
            }
            .alert("Error", isPresented: $showAlert) {
                Button("OK") {}
            } message: { Text(alertMessage) }
            .alert("Share with OpenAI?", isPresented: Binding(
                get: { pendingAnalysis != nil }, set: { if !$0 { pendingAnalysis = nil } }
            ), presenting: pendingAnalysis) { record in
                Button("Send this night") { analyzeWithAI(record) }
                Button("Cancel", role: .cancel) {}
            } message: { record in
                Text("Send the date (\(record.dateFormatted)), sleep and stage durations, awakenings, bed and wake times, and sleep goal to OpenAI for analysis. API charges may apply. Stats forecasts stay on device.")
            }
            // Build dates once on appear, and refresh when records change
            .task {
                cachedDates = buildDates()
                hasAPIKey = APIKeyStore.read() != nil
            }
            .onChange(of: allRecords.count) {
                let newDates = buildDates()
                cachedDates = newDates
                // Clamp selectedDate to valid range
                if !newDates.contains(selectedDate) {
                    let clamped = newDates.last ?? Calendar.current.startOfDay(for: Date())
                    selectedDate = clamped
                    scrollID = clamped
                }
            }
            // When calendar picker changes selectedDate, sync scrollID
            .onChange(of: selectedDate) { _, newDate in
                if scrollID != newDate { scrollID = newDate }
            }
        }
    }

    // MARK: - Date Header

    private var dateHeader: some View {
        HStack {
            Button {
                if let prev = prevDate {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        selectedDate = prev
                        scrollID = prev
                    }
                }
            } label: {
                Image(systemName: "chevron.left").font(.title3.weight(.semibold))
            }
            .disabled(prevDate == nil)

            Spacer()

            Button { showDatePicker = true } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text(dateLabel(for: selectedDate)).font(.headline)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(selectedDate.formatted(.dateTime.month().day().weekday(.wide)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .sheet(isPresented: $showDatePicker) {
                DatePickerSheet(
                    selectedDate: $selectedDate,
                    minDate: cachedDates.first ?? Calendar.current.date(byAdding: .day, value: -30, to: Date())!,
                    maxDate: Calendar.current.startOfDay(for: Date())
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }

            Spacer()

            Button {
                if let next = nextDate {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        selectedDate = next
                        scrollID = next
                    }
                }
            } label: {
                Image(systemName: "chevron.right").font(.title3.weight(.semibold))
            }
            .disabled(nextDate == nil)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func dateLabel(for date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: - Day Page

    @ViewBuilder
    private func dayPage(for date: Date) -> some View {
        if let record = record(for: date) {
            ScrollView {
                VStack(spacing: 16) {
                    scoreSection(record)
                    goalProgressCard(record)
                    stageBreakdownCard(record)
                    RestednessCheckInCard(record: record)
                    if record.durationScore != nil {
                        scoreBreakdownCard(record)
                    }
                    aiInsightCard(record)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        } else {
            noDataView(for: date)
        }
    }

    // MARK: - Score Section

    private func scoreSection(_ record: SleepRecord) -> some View {
        VStack(spacing: 6) {
            if let score = record.aiScore {
                ScoreRingView(score: score, size: 150)
                    .padding(.top, 8)

                if let summary = record.aiSummary, !summary.isEmpty {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            } else {
                // No AI score yet — show placeholder ring
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.15), lineWidth: 13)
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text("No score yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 150, height: 150)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }

    // MARK: - Goal Progress

    private func goalProgressCard(_ record: SleepRecord) -> some View {
        SleepCard(title: "Sleep Goal") {
            let goalMin = sleepGoalMinutes
            let actual = record.totalSleep
            let fraction = min(actual / goalMin, 1.0)
            let delta = actual - goalMin

            VStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.indigo.opacity(0.12))
                        Capsule()
                            .fill(delta >= 0 ? Color.green : Color.indigo)
                            .frame(width: geo.size.width * fraction)
                            .animation(.easeOut(duration: 0.6), value: actual)
                    }
                }
                .frame(height: 10)

                HStack {
                    Text(record.totalSleepFormatted)
                        .font(.headline)
                    Spacer()
                    Text(formatDelta(delta))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(delta >= 0 ? .green : .orange)
                    Text("of \(formatMinutes(goalMin))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Sleep Stages

    private func stageBreakdownCard(_ record: SleepRecord) -> some View {
        let deep = min(record.deepSleep, record.totalSleep)
        let rem = min(record.remSleep, max(0, record.totalSleep - deep))
        let core = max(0, record.totalSleep - deep - rem)
        let total = max(record.totalSleep, 1)

        return SleepCard(title: "Sleep Stages · From Apple Health") {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    Capsule().fill(Color.indigo)
                        .frame(width: max(0, geometry.size.width * deep / total))
                    Capsule().fill(Color.cyan)
                        .frame(width: max(0, geometry.size.width * rem / total))
                    Capsule().fill(Color.teal.opacity(0.75))
                        .frame(width: max(0, geometry.size.width * core / total))
                }
            }
            .frame(height: 12)

            HStack(alignment: .top, spacing: 8) {
                stageValue("Deep", minutes: deep, color: .indigo)
                stageValue("REM", minutes: rem, color: .cyan)
                stageValue("Core / other", minutes: core, color: .teal)
            }

            HStack {
                Label("Awake", systemImage: "eye")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(record.awakeCount) times")
                    .fontWeight(.medium)
            }
            .font(.subheadline)

            Text("Stage estimates come from Apple Health and can vary by device.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func stageValue(_ title: String, minutes: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(formatMinutes(minutes))
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Score Breakdown

    private func scoreBreakdownCard(_ record: SleepRecord) -> some View {
        SleepCard(title: "Score Breakdown") {
            VStack(spacing: 10) {
                ScoreBreakdownRow(
                    label: "Duration",
                    value: record.durationScore ?? 0,
                    maxValue: 40,
                    color: .indigo
                )
                ScoreBreakdownRow(
                    label: "Deep Sleep",
                    value: record.deepScore ?? 0,
                    maxValue: 30,
                    color: .purple
                )
                ScoreBreakdownRow(
                    label: "Continuity",
                    value: record.continuityScore ?? 0,
                    maxValue: 30,
                    color: .cyan
                )
            }
        }
    }

    // MARK: - AI Insight Card

    private func isAnalyzing(for date: Date) -> Bool {
        let cal = Calendar.current
        return analyzingDates.contains { cal.isDate($0, inSameDayAs: date) }
    }

    private func aiInsightCard(_ record: SleepRecord) -> some View {
        SleepCard(title: "Tonight's Actions") {
            VStack(alignment: .leading, spacing: 12) {
                let actions = record.decodedActions
                let analyzing = isAnalyzing(for: record.date)

                if analyzing && actions.isEmpty {
                    // Shimmer loading state
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(0..<3, id: \.self) { _ in
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(Color.secondary.opacity(0.15))
                                    .frame(width: 24, height: 24)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.secondary.opacity(0.12))
                                    .frame(height: 16)
                            }
                        }
                    }
                    .redacted(reason: .placeholder)
                    .shimmering()
                } else if actions.isEmpty {
                    if !hasAPIKey {
                        HStack(spacing: 8) {
                            Image(systemName: "key.fill")
                                .foregroundStyle(.secondary)
                            Text("Add your OpenAI API Key in Settings to enable analysis.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Button("Analyze this night with OpenAI") { pendingAnalysis = record }
                    }
                } else {
                    ForEach(Array(actions.enumerated()), id: \.offset) { idx, action in
                        ActionCheckRow(action: action, recordDate: record.date, index: idx)
                    }
                }
            }
        }
    }

    // MARK: - No Data

    @ViewBuilder
    private func noDataView(for date: Date) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "bed.double")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text("No Data")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
            Text("No sleep record for this date")
                .font(.subheadline)
                .foregroundStyle(.tertiary)

            if Calendar.current.isDateInToday(date) || Calendar.current.isDateInYesterday(date) {
                Button { syncFromHealthKit() } label: {
                    Label(isSyncing ? "Syncing…" : "Sync from HealthKit",
                          systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSyncing)
            }
            Spacer()
        }
    }

    // MARK: - Helpers

    private func formatMinutes(_ m: Double) -> String {
        "\(Int(m) / 60)h \(Int(m) % 60)m"
    }

    private func formatDelta(_ delta: Double) -> String {
        let abs = Swift.abs(delta)
        let sign = delta >= 0 ? "+" : "-"
        return "\(sign)\(Int(abs) / 60)h \(Int(abs) % 60)m"
    }

    // MARK: - Actions

    private func syncFromHealthKit() {
        Task {
            isSyncing = true
            defer { isSyncing = false }
            do {
                try await healthKitService.requestAuthorization()
                let allSleepData = try await healthKitService.fetchRecentSleep(days: syncDays)

                // An empty HealthKit query can also mean unavailable read access.
                let calendar = Calendar.current
                guard !allSleepData.isEmpty else {
                    alertMessage = "No sleep data found in HealthKit for the last \(syncDays) days."
                    showAlert = true
                    return
                }

                for data in allSleepData {
                    let existing = allRecords.first { calendar.isDate($0.date, inSameDayAs: data.nightDate) }
                    let recentBedTimes = allRecords.prefix(6).map(\.bedTime) + [data.bedTime]
                    let consistency = healthKitService.calculateConsistencyScore(recentBedTimes: Array(recentBedTimes))

                    if let r = existing {
                        r.totalSleep = data.totalSleep; r.deepSleep = data.deepSleep
                        r.remSleep = data.remSleep; r.awakeCount = data.awakeCount
                        r.bedTime = data.bedTime; r.wakeTime = data.wakeTime
                        r.consistencyScore = consistency
                    } else {
                        modelContext.insert(SleepRecord(
                            date: data.nightDate, totalSleep: data.totalSleep,
                            deepSleep: data.deepSleep, remSleep: data.remSleep,
                            awakeCount: data.awakeCount, bedTime: data.bedTime,
                            wakeTime: data.wakeTime, consistencyScore: consistency
                        ))
                    }
                }
                try modelContext.save()
            } catch {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
    }

    private func analyzeWithAI(_ record: SleepRecord) {
        let day = Calendar.current.startOfDay(for: record.date)
        Task {
            analyzingDates.insert(day)
            defer { analyzingDates.remove(day) }
            do {
                let service = OpenAIService()
                let result = try await service.analyzeSleep(record: record, goalMinutes: sleepGoalMinutes)
                applyAIResult(result, to: record)
            } catch {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
    }

    private func applyAIResult(_ result: OpenAIService.AIResult, to record: SleepRecord) {
        record.aiScore = result.score
        record.aiSummary = result.summary
        record.aiAnalysis = result.summary
        record.durationScore = result.durationScore
        record.deepScore = result.deepScore
        record.continuityScore = result.continuityScore

        if let data = try? JSONEncoder().encode(result.actions),
           let json = String(data: data, encoding: .utf8) {
            record.aiActions = json
        }
    }
}

// MARK: - Action Check Row

private struct ActionCheckRow: View {
    let action: String
    let recordDate: Date
    let index: Int

    private var key: String {
        let d = DateFormatter()
        d.dateFormat = "yyyy-MM-dd"
        return "task_\(d.string(from: recordDate))_\(index)"
    }

    @AppStorage("") private var checked: Bool = false

    init(action: String, recordDate: Date, index: Int) {
        self.action = action
        self.recordDate = recordDate
        self.index = index
        let d = DateFormatter()
        d.dateFormat = "yyyy-MM-dd"
        let k = "task_\(d.string(from: recordDate))_\(index)"
        _checked = AppStorage(wrappedValue: false, k)
    }

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.3)) { checked.toggle() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? .green : .secondary)
                Text(action)
                    .font(.subheadline)
                    .foregroundStyle(checked ? .secondary : .primary)
                    .strikethrough(checked, color: .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Date Picker Sheet

private struct DatePickerSheet: View {
    @Binding var selectedDate: Date
    let minDate: Date
    let maxDate: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Jump to Date").font(.headline)
                Spacer()
                Button("Done") { dismiss() }.fontWeight(.semibold)
            }
            .padding()

            DatePicker("", selection: $selectedDate, in: minDate...maxDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .onChange(of: selectedDate) { dismiss() }
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(for: SleepRecord.self, inMemory: true)
        .environment(HealthKitService())
}
