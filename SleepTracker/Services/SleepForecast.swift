import Foundation

/// Day is the local calendar offset of the wake date from today.
nonisolated enum SleepForecast {
    struct Night: Hashable, Sendable {
        let day: Int
        let minutes: Double
        let bedtime: Double // minutes relative to midnight
        let wakes: Int
        let weekend: Bool
    }

    struct Trial: Sendable {
        let day: Int
        let actual, model, baseline: Double
    }

    struct Report: Sendable {
        let nights: Int
        let examples: Int
        let trials: [Trial]
        let estimate: Double?
        let usesModel: Bool
        let unusualDelta: Double?

        var modelMAE: Double { mean(trials.map { abs($0.model - $0.actual) }) }
        var baselineMAE: Double { mean(trials.map { abs($0.baseline - $0.actual) }) }
    }

    private struct Row {
        let x: [Double]
        let y: Double
    }

    private static func mean(_ a: [Double]) -> Double {
        a.reduce(0, +) / Double(max(1, a.count))
    }

    private static func median(_ a: [Double]) -> Double {
        let sorted = a.sorted()
        return (sorted[(a.count - 1) / 2] + sorted[a.count / 2]) / 2
    }

    static func evaluate(_ input: [Night], tomorrowWeekend: Bool) -> Report {
        // Drop ambiguous dates instead of learning twice from conflicting imports.
        let groups = Dictionary(grouping: input.filter { (-89...0).contains($0.day) }, by: \.day)
        let nights = groups.compactMap { group -> Night? in
            guard group.value.count == 1, let n = group.value.first,
                  (60...960).contains(n.minutes), (-360...720).contains(n.bedtime),
                  (0...200).contains(n.wakes) else { return nil }
            return n
        }.sorted { $0.day < $1.day }

        func features(day: Int, weekend: Bool) -> [Double]? {
            let week = nights.filter { $0.day >= day - 7 && $0.day < day }
            guard week.count >= 4, let last = week.last, last.day == day - 1 else { return nil }
            let avg = mean(week.map(\.minutes))
            let variance = mean(week.map { pow($0.minutes - avg, 2) })
            return [avg, last.minutes, variance.squareRoot(), last.bedtime,
                    Double(last.wakes), weekend ? 1 : 0]
        }

        var train = [Row]()
        var trials = [Trial]()
        for night in nights {
            guard let x = features(day: night.day, weekend: night.weekend) else { continue }
            if train.count >= 21 {
                trials.append(Trial(day: night.day, actual: night.minutes,
                                    model: predict(train, x), baseline: x[0]))
            }
            train.append(Row(x: x, y: night.minutes))
        }
        trials = Array(trials.suffix(28))
        let useModel = trials.count >= 7 &&
            mean(trials.map { abs($0.model - $0.actual) }) < mean(trials.map { abs($0.baseline - $0.actual) })
        let estimate = features(day: 1, weekend: tomorrowWeekend).map {
            useModel ? predict(train, $0) : $0[0]
        }
        let prior = nights.filter { (-28 ... -1).contains($0.day) }.map(\.minutes)
        var unusual: Double?
        if prior.count >= 14, let last = nights.last, last.day == 0 {
            let center = median(prior)
            let mad = median(prior.map { abs($0 - center) })
            let delta = last.minutes - center
            if abs(delta) >= max(60, 3 * 1.4826 * mad) { unusual = delta }
        }
        return Report(nights: nights.count, examples: train.count, trials: trials,
                      estimate: estimate, usesModel: useModel && estimate != nil, unusualDelta: unusual)
    }

    /// Standardize within each training fold. Solve (ZᵀZ + λI)w = Zᵀ(y − ȳ)
    /// by elimination without pivoting (positive definite for λ > 0).
    private static func predict(_ rows: [Row], _ x: [Double]) -> Double {
        let p = x.count
        let center = mean(rows.map(\.y))
        let mu = x.indices.map { j in mean(rows.map { $0.x[j] }) }
        let scale = x.indices.map { j in
            let sd = mean(rows.map { pow($0.x[j] - mu[j], 2) }).squareRoot()
            return sd < 1e-6 ? 1 : sd
        }
        func standardize(_ v: [Double]) -> [Double] {
            x.indices.map { (v[$0] - mu[$0]) / scale[$0] }
        }
        var a = Array(repeating: Array(repeating: 0.0, count: p + 1), count: p)
        for row in rows {
            let z = standardize(row.x)
            for i in x.indices {
                for j in x.indices { a[i][j] += z[i] * z[j] }
                a[i][p] += z[i] * (row.y - center)
            }
        }
        for i in x.indices { a[i][i] += 10 }
        for i in x.indices {
            let pivot = a[i][i]
            for j in i...p { a[i][j] /= pivot }
            for k in x.indices where k != i {
                let factor = a[k][i]
                for j in i...p { a[k][j] -= factor * a[i][j] }
            }
        }
        let z = standardize(x)
        let value = x.indices.reduce(center) { $0 + z[$1] * a[$1][p] }
        return min(960, max(60, value))
    }
}
