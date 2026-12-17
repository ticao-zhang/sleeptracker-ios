import Foundation

typealias Night = SleepForecast.Night
func night(_ day: Int, _ minutes: Double) -> Night {
    Night(day: day, minutes: minutes, bedtime: 0, wakes: 1, weekend: abs(day % 7) < 2)
}
func run(_ data: [Night]) -> SleepForecast.Report {
    SleepForecast.evaluate(data, tomorrowWeekend: false)
}
let flat = (-89...0).map { night($0, 420) }
precondition(run([]).estimate == nil)
precondition(run(Array(flat.suffix(3))).estimate == nil)
precondition(run(Array(flat.suffix(4))).estimate == 420)
precondition(run(Array(flat.dropLast())).estimate == nil)
precondition(run(flat + [night(0, 450)]).estimate == nil)
let constant = run(flat)
precondition(constant.trials.count == 28 && constant.modelMAE == 0 && !constant.usesModel)
let weekly = (-89...0).map { night($0, abs($0 % 7) < 2 ? 490 : 400) }
let fit = run(weekly.reversed())
precondition(fit.usesModel && fit.modelMAE < fit.baselineMAE && fit.estimate! < 410)
precondition(!run(Array(weekly.suffix(31))).usesModel)
let changed = run(Array(weekly.dropLast()) + [night(0, 250)])
precondition(changed.unusualDelta == -150)
precondition(changed.trials.map(\.model) == fit.trials.map(\.model))
precondition(changed.trials.map(\.baseline) == fit.trials.map(\.baseline))
precondition(run(flat + [night(1, 300), night(-90, 200)]).nights == 90)
precondition(run([night(0, .nan)]).nights == 0)
print("PASS • Synthetic weekly fixture only • MAE in minutes:", fit.modelMAE, fit.baselineMAE)
