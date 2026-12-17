import Foundation

/// A personal, on-device regression model for a user's morning restedness rating.
/// Inputs for each night are built only from the seven nights before it.
nonisolated enum SleepQualityForecast {
    struct Night: Hashable, Sendable {
        let day: Int
        let minutes: Double
        let deepMinutes: Double
        let remMinutes: Double
        let bedtime: Double
        let wakes: Int
        let weekend: Bool
        let rating: Int?
    }

    struct Trial: Sendable {
        let day: Int
        let actual: Double
        let model: Double
        let baseline: Double
    }

    struct Report: Sendable {
        let nights: Int
        let ratedNights: Int
        let trainingExamples: Int
        let trials: [Trial]
        let estimate: Double?
        let usesModel: Bool

        var modelMAE: Double { mean(trials.map { abs($0.model - $0.actual) }) }
        var baselineMAE: Double { mean(trials.map { abs($0.baseline - $0.actual) }) }
    }

    private struct Row {
        let x: [Double]
        let y: Double
    }

    private static func mean(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    static func evaluate(_ input: [Night], tomorrowWeekend: Bool) -> Report {
        let grouped = Dictionary(grouping: input.filter { (-89...0).contains($0.day) }, by: \.day)
        let nights = grouped.compactMap { _, values -> Night? in
            guard values.count == 1, let n = values.first,
                  n.minutes.isFinite, n.deepMinutes.isFinite, n.remMinutes.isFinite,
                  n.bedtime.isFinite, (60...960).contains(n.minutes),
                  n.deepMinutes >= 0, n.remMinutes >= 0,
                  n.deepMinutes + n.remMinutes <= n.minutes + 1,
                  (0...200).contains(n.wakes), (-360...720).contains(n.bedtime),
                  n.rating.map({ (1...5).contains($0) }) ?? true else { return nil }
            return n
        }.sorted { $0.day < $1.day }

        func features(for day: Int, weekend: Bool) -> [Double]? {
            let week = nights.filter { $0.day >= day - 7 && $0.day < day }
            guard week.count >= 4, week.last?.day == day - 1 else { return nil }
            let durations = week.map(\.minutes)
            let averageDuration = mean(durations)
            let durationSD = mean(durations.map { pow($0 - averageDuration, 2) }).squareRoot()
            let averageDeep = mean(week.map { $0.deepMinutes / $0.minutes })
            let averageREM = mean(week.map { $0.remMinutes / $0.minutes })
            let bedtimes = week.map(\.bedtime)
            let averageBedtime = mean(bedtimes)
            let bedtimeSD = mean(bedtimes.map { pow($0 - averageBedtime, 2) }).squareRoot()
            return [averageDuration, durations.last ?? averageDuration, durationSD,
                    averageDeep, averageREM, mean(week.map { Double($0.wakes) }),
                    averageBedtime, bedtimeSD, weekend ? 1 : 0]
        }

        func recentRatingMean(before day: Int) -> Double? {
            let ratings = nights
                .filter { $0.day >= day - 7 && $0.day < day }
                .compactMap(\.rating)
            guard ratings.count >= 2 else { return nil }
            return mean(ratings.map(Double.init))
        }

        var training = [Row]()
        var trials = [Trial]()
        for night in nights {
            guard let x = features(for: night.day, weekend: night.weekend),
                  let rating = night.rating else { continue }
            if training.count >= 21, let baseline = recentRatingMean(before: night.day) {
                trials.append(Trial(day: night.day, actual: Double(rating),
                                    model: predict(training, x), baseline: baseline))
            }
            training.append(Row(x: x, y: Double(rating)))
        }
        trials = Array(trials.suffix(28))
        let usesModel = trials.count >= 7 && mean(trials.map { abs($0.model - $0.actual) }) <
            mean(trials.map { abs($0.baseline - $0.actual) })

        let estimate: Double? = {
            guard let baseline = recentRatingMean(before: 1) else { return nil }
            guard usesModel, let x = features(for: 1, weekend: tomorrowWeekend) else { return baseline }
            return predict(training, x)
        }()

        return Report(nights: nights.count, ratedNights: nights.compactMap(\.rating).count,
                      trainingExamples: training.count, trials: trials,
                      estimate: estimate, usesModel: usesModel && estimate != nil)
    }

    /// Standardize from earlier examples only and solve a ridge regression with λ = 10.
    private static func predict(_ rows: [Row], _ x: [Double]) -> Double {
        let count = x.count
        let targetMean = mean(rows.map(\.y))
        let centers = x.indices.map { j in mean(rows.map { $0.x[j] }) }
        let scales = x.indices.map { j in
            let sd = mean(rows.map { pow($0.x[j] - centers[j], 2) }).squareRoot()
            return sd < 1e-6 ? 1 : sd
        }
        func standardize(_ values: [Double]) -> [Double] {
            x.indices.map { (values[$0] - centers[$0]) / scales[$0] }
        }

        var matrix = Array(repeating: Array(repeating: 0.0, count: count + 1), count: count)
        for row in rows {
            let z = standardize(row.x)
            for i in x.indices {
                for j in x.indices { matrix[i][j] += z[i] * z[j] }
                matrix[i][count] += z[i] * (row.y - targetMean)
            }
        }
        for i in x.indices { matrix[i][i] += 10 }
        for i in x.indices {
            let pivot = matrix[i][i]
            for j in i...count { matrix[i][j] /= pivot }
            for k in x.indices where k != i {
                let factor = matrix[k][i]
                for j in i...count { matrix[k][j] -= factor * matrix[i][j] }
            }
        }

        let z = standardize(x)
        let value = x.indices.reduce(targetMean) { $0 + z[$1] * matrix[$1][count] }
        return min(5, max(1, value))
    }
}
