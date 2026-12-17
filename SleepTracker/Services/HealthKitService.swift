import Foundation
import HealthKit
import SwiftData

@Observable
final class HealthKitService {
    var authorizationStatus: String = "Unknown"
    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let store = HKHealthStore()
    private var observerQuery: HKObserverQuery?

    // Called when HealthKit delivers new sleep data in the background.
    // The app sets this to persist the fresh data into SwiftData.
    @ObservationIgnored
    var onBackgroundUpdate: (@Sendable () async -> Void)?

    func requestAuthorization() async throws {
        guard isAvailable else {
            authorizationStatus = "Not Available"
            return
        }
        let sleepType = HKCategoryType(.sleepAnalysis)
        try await store.requestAuthorization(toShare: [], read: [sleepType])
        authorizationStatus = "Request completed"
    }

    /// Call once at app launch. Registers an observer so HealthKit wakes the
    /// app (or calls back while active) whenever new sleep data arrives.
    func enableBackgroundSync() {
        guard isAvailable else { return }
        let sleepType = HKCategoryType(.sleepAnalysis)

        // Enable background delivery — iOS will wake the app up to hourly
        store.enableBackgroundDelivery(for: sleepType, frequency: .immediate) { _, error in
            if let error { print("Background delivery error: \(error)") }
        }

        // Observer query — fires both in foreground and after background wakeup
        let query = HKObserverQuery(sampleType: sleepType, predicate: nil) {
            [weak self] _, completionHandler, error in
            guard error == nil, let self else {
                completionHandler()
                return
            }
            Task {
                await self.onBackgroundUpdate?()
                completionHandler() // must call so iOS knows we finished
            }
        }
        store.execute(query)
        observerQuery = query
    }

    /// Fetch sleep data for all available nights in the last `days` days.
    func fetchRecentSleep(days: Int = 14) async throws -> [SleepData] {
        var results: [SleepData] = []
        for daysBack in 0..<days {
            if let data = try await fetchSleepForNight(daysBack: daysBack) {
                results.append(data)
            }
        }
        return results
    }

    /// Fetch sleep data for a specific night. daysBack=0 means last night, 1 means the night before, etc.
    /// Returns nil if no sleep data found for that night.
    func fetchSleepForNight(daysBack: Int) async throws -> SleepData? {
        let calendar = Calendar.current
        let now = Date()

        // The "reference day" is today minus daysBack
        guard let referenceDay = calendar.date(byAdding: .day, value: -daysBack, to: now),
              let windowStart = calendar.date(bySettingHour: 18, minute: 0, second: 0,
                                              of: calendar.date(byAdding: .day, value: -1, to: referenceDay)!),
              let windowEnd = calendar.date(bySettingHour: 12, minute: 0, second: 0,
                                            of: referenceDay) else {
            throw HealthKitError.invalidDateRange
        }

        let sleepType = HKCategoryType(.sleepAnalysis)
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleepType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )

        let samples = try await descriptor.result(for: store)
        guard !samples.isEmpty else {
            return nil
        }

        var deepMinutes: Double = 0
        var remMinutes: Double = 0
        var coreMinutes: Double = 0
        var awakeCount: Int = 0
        var earliestStart: Date = .distantFuture
        var latestEnd: Date = .distantPast

        for sample in samples {
            let duration = sample.endDate.timeIntervalSince(sample.startDate) / 60.0
            let value = HKCategoryValueSleepAnalysis(rawValue: sample.value)

            switch value {
            case .asleepDeep:
                deepMinutes += duration
            case .asleepREM:
                remMinutes += duration
            case .asleepCore:
                coreMinutes += duration
            case .asleepUnspecified:
                coreMinutes += duration
            case .awake:
                awakeCount += 1
            default:
                break
            }

            // Track bed/wake times only for actual sleep stages
            if value == .asleepDeep || value == .asleepREM || value == .asleepCore || value == .asleepUnspecified {
                if sample.startDate < earliestStart {
                    earliestStart = sample.startDate
                }
                if sample.endDate > latestEnd {
                    latestEnd = sample.endDate
                }
            }
        }

        let totalMinutes = deepMinutes + remMinutes + coreMinutes

        guard totalMinutes > 0 else {
            return nil
        }

        // nightDate = the "reference day" (the morning you woke up)
        let nightDate = calendar.date(byAdding: .day, value: -daysBack, to: calendar.startOfDay(for: now))!

        return SleepData(
            nightDate: nightDate,
            totalSleep: totalMinutes,
            deepSleep: deepMinutes,
            remSleep: remMinutes,
            awakeCount: awakeCount,
            bedTime: earliestStart,
            wakeTime: latestEnd
        )
    }


    func calculateConsistencyScore(recentBedTimes: [Date]) -> Double {
        guard recentBedTimes.count >= 2 else { return 0 }

        // Convert bedTimes to minutes since 8 PM (to handle midnight crossing)
        let minuteValues: [Double] = recentBedTimes.map { bedTime in
            let calendar = Calendar.current
            let hour = calendar.component(.hour, from: bedTime)
            let minute = calendar.component(.minute, from: bedTime)
            var totalMinutes = Double(hour * 60 + minute)
            // Normalize: times before 8 PM are next-day (add 24h)
            if hour < 20 {
                totalMinutes += 24 * 60
            }
            return totalMinutes
        }

        let mean = minuteValues.reduce(0, +) / Double(minuteValues.count)
        let variance = minuteValues.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(minuteValues.count)
        return variance.squareRoot()
    }
}

struct SleepData {
    let nightDate: Date   // The date this sleep belongs to (morning of wake-up)
    let totalSleep: Double
    let deepSleep: Double
    let remSleep: Double
    let awakeCount: Int
    let bedTime: Date
    let wakeTime: Date
}

enum HealthKitError: LocalizedError {
    case invalidDateRange
    case noData

    var errorDescription: String? {
        switch self {
        case .invalidDateRange: return "Invalid date range"
        case .noData: return "No sleep data found for last night"
        }
    }
}
