import Foundation
import SwiftData

@Model
final class SleepRecord {
    var id: UUID = UUID()
    var date: Date
    var totalSleep: Double
    var deepSleep: Double
    var remSleep: Double
    var awakeCount: Int
    var bedTime: Date
    var wakeTime: Date
    var consistencyScore: Double

    // Legacy full-text AI analysis
    var aiScore: Int?
    var aiAnalysis: String?

    // Structured AI output (v2)
    var aiSummary: String?          // One-line summary
    var aiActions: String?          // JSON-encoded [String]
    var durationScore: Int?         // 0-40
    var deepScore: Int?             // 0-30
    var continuityScore: Int?       // 0-30

    // Optional morning label used as the target for the on-device quality model.
    // 1 = not rested, 5 = very rested.
    var restednessRating: Int?

    init(date: Date, totalSleep: Double, deepSleep: Double, remSleep: Double,
         awakeCount: Int, bedTime: Date, wakeTime: Date, consistencyScore: Double) {
        self.date = date
        self.totalSleep = totalSleep
        self.deepSleep = deepSleep
        self.remSleep = remSleep
        self.awakeCount = awakeCount
        self.bedTime = bedTime
        self.wakeTime = wakeTime
        self.consistencyScore = consistencyScore
    }

    // MARK: - Computed

    var totalSleepFormatted: String {
        let h = Int(totalSleep) / 60
        let m = Int(totalSleep) % 60
        return "\(h)h \(m)m"
    }

    var deepSleepFormatted: String {
        let h = Int(deepSleep) / 60
        let m = Int(deepSleep) % 60
        return "\(h)h \(m)m"
    }

    var remSleepFormatted: String {
        let h = Int(remSleep) / 60
        let m = Int(remSleep) % 60
        return "\(h)h \(m)m"
    }

    var bedTimeFormatted: String {
        bedTime.formatted(date: .omitted, time: .shortened)
    }

    var wakeTimeFormatted: String {
        wakeTime.formatted(date: .omitted, time: .shortened)
    }

    var dateFormatted: String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    /// Deep sleep as a percentage of total sleep
    var deepSleepPercent: Int {
        guard totalSleep > 0 else { return 0 }
        return Int((deepSleep / totalSleep) * 100)
    }

    /// Decoded action strings from aiActions JSON
    var decodedActions: [String] {
        guard let json = aiActions,
              let data = json.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return arr
    }
}
