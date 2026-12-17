import SwiftUI
import Charts

struct ForecastCard: View {
    let records: [SleepRecord]
    let goal: Double
    var demo = false
    @State private var report: SleepForecast.Report?
    @State private var showDemo = false

    private struct Input: Hashable, Sendable {
        let today: Date
        let nights: [SleepForecast.Night]
        let weekend: Bool
    }

    private func snapshot(_ date: Date) -> Input {
        let cal = Calendar.current
        let today = cal.startOfDay(for: date)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        var nights = [SleepForecast.Night]()
        if demo {
            for d in -89...0 {
                let day = cal.date(byAdding: .day, value: d, to: today)!
                let weekend = cal.isDateInWeekend(day)
                let minutes = d == 0 ? 312 : (weekend ? 480 : 407) + (d * 13 % 31)
                nights.append(.init(day: d, minutes: Double(minutes), bedtime: Double(d % 40),
                                    wakes: abs(d % 4), weekend: weekend))
            }
        } else {
            for r in records {
                let day = cal.startOfDay(for: r.date)
                guard let d = cal.dateComponents([.day], from: today, to: day).day,
                      (-89...0).contains(d), r.wakeTime <= date,
                      r.totalSleep <= r.wakeTime.timeIntervalSince(r.bedTime) / 60 + 1,
                      r.deepSleep + r.remSleep <= r.totalSleep + 1 else { continue }
                let h = cal.component(.hour, from: r.bedTime)
                let offset = (h >= 18 ? h - 24 : h) * 60 + cal.component(.minute, from: r.bedTime)
                nights.append(.init(day: d, minutes: r.totalSleep, bedtime: Double(offset),
                                    wakes: r.awakeCount, weekend: cal.isDateInWeekend(day)))
            }
        }
        return Input(today: today, nights: nights, weekend: cal.isDateInWeekend(tomorrow))
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            let input = snapshot(context.date)
            SleepCard(title: demo ? "Demo · Synthetic data" : "Tonight’s forecast") {
                if let report {
                    details(report, today: input.today)
                } else { ProgressView() }
                if !demo {
                    Button("Explore a sample forecast") { showDemo = true }
                        .font(.footnote)
                }
            }
            .task(id: input) {
                let result = await Task.detached(priority: .utility) {
                    SleepForecast.evaluate(input.nights, tomorrowWeekend: input.weekend)
                }.value
                if !Task.isCancelled { report = result }
            }
        }
        .sheet(isPresented: $showDemo) {
            NavigationStack {
                ScrollView {
                    ForecastCard(records: [], goal: goal, demo: true).padding()
                }
                .navigationTitle("Sample forecast")
                .toolbar { Button("Done") { showDemo = false } }
            }
        }
    }

    @ViewBuilder
    private func details(_ r: SleepForecast.Report, today: Date) -> some View {
        if let estimate = r.estimate {
            let m = Int(estimate.rounded())
            Text("\(m / 60)h \(m % 60)m").font(.largeTitle.bold()).monospacedDigit()
            let gap = m - Int(goal.rounded())
            Text(gap == 0 ? "At your goal" : "\(abs(gap)) min \(gap < 0 ? "below" : "above") your goal")
            Label(r.usesModel ? "Personalized ridge regression" : "7-day average",
                  systemImage: "iphone").font(.subheadline).foregroundStyle(.teal)
        } else {
            Text("Sync in Today. A forecast needs last night and at least 4 valid nights in the past 7 days.")
        }
        if let delta = r.unusualDelta {
            Label("Last night was \(Int(abs(delta).rounded())) min \(delta < 0 ? "shorter" : "longer") than your usual median. Check for missing watch data.",
                  systemImage: "moon.stars").font(.subheadline)
        }
        DisclosureGroup("How accurate is it?") {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(r.nights) valid nights in 90 days · \(r.examples) training examples")
                if !r.trials.isEmpty {
                    Text("Mean absolute error over \(r.trials.count) past forecasts").bold()
                    LabeledContent("Ridge", value: String(format: "%.1f min", r.modelMAE))
                    LabeledContent("7-day average", value: String(format: "%.1f min", r.baselineMAE))
                    Chart(r.trials, id: \.day) { t in
                        let date = Calendar.current.date(byAdding: .day, value: t.day, to: today)!
                        ForEach(["Actual", "Ridge", "Average"], id: \.self) { name in
                            let value = name == "Actual" ? t.actual : (name == "Ridge" ? t.model : t.baseline)
                            LineMark(x: .value("Wake date", date), y: .value("Hours", value / 60))
                                .foregroundStyle(by: .value("Series", name))
                                .symbol(by: .value("Series", name))
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 170)
                }
                Text("Each test uses only earlier nights. After 21 training examples, we compare up to 28 forecasts. Ridge needs at least 7 tests and a lower error to replace the average.")
                Text("Duration, variability, bedtime, awakenings and weekend patterns are processed on this device. Estimates can change as sleep data syncs.")
            }.font(.footnote).padding(.top, 6)
        }
    }
}
