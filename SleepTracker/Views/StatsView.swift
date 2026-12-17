import SwiftUI
import SwiftData
import Charts

struct StatsView: View {
    @Query(sort: \SleepRecord.date, order: .reverse) private var allRecords: [SleepRecord]
    @AppStorage("sleep_goal_minutes") private var sleepGoalMinutes: Double = 450

    private var last7: [SleepRecord] { Array(allRecords.prefix(7)).reversed() }

    // MARK: - Computed stats

    private var avgTotalSleep: Double {
        guard !last7.isEmpty else { return 0 }
        return last7.map(\.totalSleep).reduce(0, +) / Double(last7.count)
    }

    private var avgDeepPercent: Double {
        guard !last7.isEmpty else { return 0 }
        let pcts = last7.map { $0.totalSleep > 0 ? $0.deepSleep / $0.totalSleep * 100 : 0 }
        return pcts.reduce(0, +) / Double(last7.count)
    }

    private var qualityReport: SleepQualityForecast.Report {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let nights = allRecords.compactMap { record -> SleepQualityForecast.Night? in
            let wakeDay = calendar.startOfDay(for: record.date)
            guard let day = calendar.dateComponents([.day], from: today, to: wakeDay).day,
                  (-89...0).contains(day) else { return nil }
            let hour = calendar.component(.hour, from: record.bedTime)
            let minute = calendar.component(.minute, from: record.bedTime)
            let bedtime = Double((hour >= 18 ? hour - 24 : hour) * 60 + minute)
            return SleepQualityForecast.Night(
                day: day,
                minutes: record.totalSleep,
                deepMinutes: record.deepSleep,
                remMinutes: record.remSleep,
                bedtime: bedtime,
                wakes: record.awakeCount,
                weekend: calendar.isDateInWeekend(wakeDay),
                rating: record.restednessRating
            )
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return SleepQualityForecast.evaluate(nights, tomorrowWeekend: calendar.isDateInWeekend(tomorrow))
    }

    private var avgAIScore: Double {
        let scored = last7.compactMap(\.aiScore)
        guard !scored.isEmpty else { return 0 }
        return Double(scored.reduce(0, +)) / Double(scored.count)
    }

    private var avgBedTime: String {
        guard !last7.isEmpty else { return "--" }
        let cal = Calendar.current
        let minutes: [Double] = last7.map {
            let h = cal.component(.hour, from: $0.bedTime)
            let m = cal.component(.minute, from: $0.bedTime)
            var total = Double(h * 60 + m)
            if h < 20 { total += 24 * 60 }
            return total
        }
        let avg = minutes.reduce(0, +) / Double(minutes.count)
        let norm = Int(avg) % (24 * 60)
        return String(format: "%02d:%02d", norm / 60, norm % 60)
    }

    /// Bedtime trend: positive = getting later, negative = earlier
    private var bedTimeTrend: Double? {
        guard last7.count >= 3 else { return nil }
        let cal = Calendar.current
        let first = last7.prefix(3).map { r -> Double in
            let h = cal.component(.hour, from: r.bedTime)
            let m = cal.component(.minute, from: r.bedTime)
            var t = Double(h * 60 + m); if h < 20 { t += 1440 }; return t
        }
        let last = last7.suffix(3).map { r -> Double in
            let h = cal.component(.hour, from: r.bedTime)
            let m = cal.component(.minute, from: r.bedTime)
            var t = Double(h * 60 + m); if h < 20 { t += 1440 }; return t
        }
        let avgFirst = first.reduce(0, +) / Double(first.count)
        let avgLast  = last.reduce(0, +)  / Double(last.count)
        return avgLast - avgFirst
    }

    // MARK: - Weekly Insights

    private var insights: [(icon: String, color: Color, text: String)] {
        var result: [(String, Color, String)] = []

        // Sleep duration vs goal
        let durationRatio = avgTotalSleep / sleepGoalMinutes
        if durationRatio >= 0.95 {
            result.append(("checkmark.circle.fill", .green,
                "You met your sleep goal this week (\(formatMinutes(avgTotalSleep)) avg)"))
        } else {
            let deficit = sleepGoalMinutes - avgTotalSleep
            result.append(("exclamationmark.circle.fill", .orange,
                "You slept \(formatMinutes(deficit)) less than goal on average"))
        }

        // Show the measured stage mix without applying a universal target.
        result.append(("brain.head.profile.fill", .indigo,
            String(format: "Deep sleep was %.0f%% of recorded sleep this week", avgDeepPercent)))

        // Bedtime trend
        if let trend = bedTimeTrend {
            if trend > 15 {
                result.append(("moon.zzz.fill", .red,
                    "Your bedtime is getting later — try sleeping earlier"))
            } else if trend < -15 {
                result.append(("moon.stars.fill", .green,
                    "Your bedtime is becoming more consistent — great trend!"))
            }
        }

        // Score trend
        if avgAIScore > 0 {
            let quality = SleepQuality.from(score: Int(avgAIScore))
            result.append((quality.icon, quality.color,
                String(format: "Weekly sleep score: %.0f (%@)", avgAIScore, quality.label)))
        }

        return result
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ForecastCard(records: allRecords, goal: sleepGoalMinutes)
                    qualityForecastCard
                    if !last7.isEmpty {
                        weeklyInsightCard
                        totalSleepChart
                        sleepStagesChart
                        summarySection
                    }
                }
                .padding()
            }
            .navigationTitle("Stats")
        }
    }

    // MARK: - Personal Quality Forecast

    private var qualityForecastCard: some View {
        let report = qualityReport
        let progress = min(Double(report.ratedNights) / 35, 1)

        return SleepCard(title: "Personal Sleep Quality Forecast") {
            if let estimate = report.estimate {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(estimate.formatted(.number.precision(.fractionLength(1))))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("/ 5")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Label(report.usesModel ? "Personalized ridge regression" : "Your recent personal average",
                      systemImage: report.usesModel ? "brain.head.profile" : "chart.line.uptrend.xyaxis")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.indigo)

                Text(report.usesModel
                     ? "Predicted morning restedness, based on your prior sleep patterns and check-ins."
                     : "The current baseline uses your recent check-ins while the personal model learns.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if !report.trials.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Rolling backtest · \(report.trials.count) past predictions")
                            .font(.caption.weight(.semibold))
                        HStack {
                            Text("Ridge MAE")
                            Spacer()
                            Text(String(format: "%.2f / 5", report.modelMAE))
                        }
                        HStack {
                            Text("7-day average MAE")
                            Spacer()
                            Text(String(format: "%.2f / 5", report.baselineMAE))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("Rate how rested you feel after each night to build a personal quality forecast.")
                    .font(.subheadline)
                ProgressView(value: progress)
                    .tint(.indigo)
                Text("\(report.ratedNights) rated nights · about 35 ratings and enough sleep history are needed to evaluate the model.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Your ratings and predictions stay on this device. This is an experimental self-report estimate, not a medical assessment.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Weekly Insight Card

    private var weeklyInsightCard: some View {
        SleepCard(title: "Weekly Insights") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(insights.enumerated()), id: \.offset) { _, insight in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: insight.icon)
                            .font(.subheadline)
                            .foregroundStyle(insight.color)
                            .frame(width: 20)
                        Text(insight.text)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                }
            }
        }
    }

    // MARK: - Charts

    private var totalSleepChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Total Sleep")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.5)

            Chart {
                ForEach(last7) { record in
                    BarMark(
                        x: .value("Date", record.date, unit: .day),
                        y: .value("Hours", record.totalSleep / 60.0)
                    )
                    .foregroundStyle(
                        record.totalSleep >= sleepGoalMinutes ? Color.green.gradient : Color.indigo.gradient
                    )
                    .cornerRadius(4)
                }
                RuleMark(y: .value("Goal", sleepGoalMinutes / 60.0))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .trailing) {
                        Text("Goal").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            }
            .frame(height: 180)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }

    private var sleepStagesChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Deep / REM / Core")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.5)

            Chart {
                ForEach(last7) { record in
                    BarMark(
                        x: .value("Date", record.date, unit: .day),
                        y: .value("Hours", record.deepSleep / 60.0)
                    )
                    .foregroundStyle(by: .value("Stage", "Deep"))
                    BarMark(
                        x: .value("Date", record.date, unit: .day),
                        y: .value("Hours", record.remSleep / 60.0)
                    )
                    .foregroundStyle(by: .value("Stage", "REM"))
                    BarMark(
                        x: .value("Date", record.date, unit: .day),
                        y: .value("Hours", max(0, record.totalSleep - record.deepSleep - record.remSleep) / 60.0)
                    )
                    .foregroundStyle(by: .value("Stage", "Core / other"))
                }
            }
            .chartForegroundStyleScale([
                "Deep": Color.indigo,
                "REM": Color.cyan,
                "Core / other": Color.teal.opacity(0.75)
            ])
            .chartYAxis { AxisMarks(position: .leading) }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            }
            .frame(height: 180)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }

    // MARK: - Summary

    private var summarySection: some View {
        SleepCard(title: "7-Day Averages") {
            HStack(spacing: 0) {
                summaryItem(value: formatMinutes(avgTotalSleep), label: "Sleep")
                Divider().frame(height: 40)
                summaryItem(value: avgBedTime, label: "Bedtime")
                Divider().frame(height: 40)
                summaryItem(
                    value: avgAIScore > 0 ? String(format: "%.0f", avgAIScore) : "--",
                    label: "Score",
                    color: avgAIScore > 0 ? SleepQuality.from(score: Int(avgAIScore)).color : .secondary
                )
            }
        }
    }

    private func summaryItem(value: String, label: String, color: Color = .primary) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.bold()).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func formatMinutes(_ m: Double) -> String {
        "\(Int(m) / 60)h \(Int(m) % 60)m"
    }
}

#Preview {
    StatsView().modelContainer(for: SleepRecord.self, inMemory: true)
}
