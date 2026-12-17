import SwiftUI

struct HistoryDetailView: View {
    let record: SleepRecord

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {

                // Score ring (if available)
                if let score = record.aiScore {
                    HStack {
                        Spacer()
                        VStack(spacing: 6) {
                            ScoreRingView(score: score, size: 120)
                            if let summary = record.aiSummary, !summary.isEmpty {
                                Text(summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        Spacer()
                    }
                    .padding(.top, 4)
                }

                // Sleep Metrics
                SleepCard(title: "Sleep Metrics") {
                    VStack(spacing: 0) {
                        detailRow("Total Sleep",  value: record.totalSleepFormatted, icon: "moon.fill")
                        Divider().padding(.leading, 32)
                        detailRow("Deep Sleep",   value: "\(record.deepSleepFormatted) (\(record.deepSleepPercent)%)", icon: "brain.head.profile.fill")
                        Divider().padding(.leading, 32)
                        detailRow("REM Sleep",    value: record.remSleepFormatted, icon: "eye.fill")
                        Divider().padding(.leading, 32)
                        detailRow("Awake Count",  value: "\(record.awakeCount)×", icon: "exclamationmark.circle.fill")
                    }
                }

                // Schedule
                SleepCard(title: "Schedule") {
                    VStack(spacing: 0) {
                        detailRow("Bedtime",     value: record.bedTimeFormatted, icon: "bed.double.fill")
                        Divider().padding(.leading, 32)
                        detailRow("Wake Time",   value: record.wakeTimeFormatted, icon: "sunrise.fill")
                        Divider().padding(.leading, 32)
                        detailRow("Consistency", value: String(format: "%.0f min σ", record.consistencyScore), icon: "arrow.triangle.2.circlepath")
                    }
                }

                // Score Breakdown
                if let dur = record.durationScore, let deep = record.deepScore, let cont = record.continuityScore {
                    SleepCard(title: "Score Breakdown") {
                        VStack(spacing: 10) {
                            ScoreBreakdownRow(label: "Duration",   value: dur,  maxValue: 40, color: .indigo)
                            ScoreBreakdownRow(label: "Deep Sleep", value: deep, maxValue: 30, color: .purple)
                            ScoreBreakdownRow(label: "Continuity", value: cont, maxValue: 30, color: .cyan)
                        }
                    }
                }

                // AI Actions
                let actions = record.decodedActions
                if !actions.isEmpty {
                    SleepCard(title: "Recommended Actions") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(actions.enumerated()), id: \.offset) { idx, action in
                                HStack(spacing: 10) {
                                    Image(systemName: "\(idx + 1).circle.fill")
                                        .foregroundStyle(.indigo)
                                    Text(action)
                                        .font(.subheadline)
                                }
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(record.date.formatted(.dateTime.month(.abbreviated).day().weekday(.wide)))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailRow(_ title: String, value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.tint)
                .frame(width: 22)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium))
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    NavigationStack {
        HistoryDetailView(record: {
            let r = SleepRecord(
                date: Date(), totalSleep: 420, deepSleep: 80, remSleep: 90,
                awakeCount: 2, bedTime: Date(), wakeTime: Date(), consistencyScore: 25
            )
            r.aiScore = 72
            r.aiSummary = "睡眠一般，醒来次数偏多。"
            r.durationScore = 32; r.deepScore = 18; r.continuityScore = 22
            r.aiActions = "[\"晚上23:30前入睡\",\"睡前30分钟不看手机\",\"减少下午咖啡因\"]"
            return r
        }())
    }
}
