import Foundation

struct ProgressionCheckIn: Codable, Equatable {
  enum Choice: String, Codable {
    case advance, keep
  }

  let exercise: ExerciseLoadKey
  let setCount: Int
  let answeredAt: Date
  let choice: Choice
}

enum ProgressionSuggestion: Equatable {
  case reps([Int])
  case weight(Int)
  case keep(String)
  case repGoalMet, topSetting, dialLimitsNeeded

  var isIncrease: Bool {
    switch self {
    case .reps, .weight: true
    case .keep, .repGoalMet, .topSetting, .dialLimitsNeeded: false
    }
  }
}

enum ProgressionLadder {
  static func rungs(for setCount: Int) -> [[Int]] {
    switch setCount {
    case 1: [[8], [10], [12]]
    case 2: [[8, 8], [10, 8], [10, 10], [12, 10], [12, 12]]
    case 3: [[8, 8, 8], [10, 8, 8], [10, 10, 8], [12, 10, 8], [12, 12, 8]]
    default: []
    }
  }
}

struct ExerciseProgression {
  struct SetResult: Identifiable {
    let planned: PlannedSet
    let actual: WorkoutSetActual
    let performedAt: Date?

    var id: PlannedSet.ID { planned.id }
    var comparableReps: Int? {
      guard let performance = actual.performance else { return nil }
      return min(performance.reps, performance.rightReps ?? performance.reps)
    }
  }

  struct Attempt: Identifiable {
    let id: UUID
    let date: Date
    let sets: [SetResult]

    var complete: Performance? {
      guard let first = sets.first?.actual.performance,
        sets.allSatisfy({ $0.actual.performance?.weightHundredths == first.weightHundredths }),
        let date = sets.compactMap(\.performedAt).max()
      else { return nil }
      let reps = sets.compactMap(\.comparableReps)
      guard reps.count == sets.count else { return nil }
      return Performance(weight: first.weightHundredths, date: date, reps: reps)
    }
  }

  struct Performance {
    let weight: Int?
    let date: Date
    let reps: [Int]

    func meets(_ targets: [Int]) -> Bool {
      reps.count == targets.count && zip(reps, targets).allSatisfy { $0.0 >= $0.1 }
    }
  }

  struct LoadPeriod {
    let weight: Int?
    let since: Date
    let lastUsed: Date
    let workouts: Int
  }

  struct LevelGain: Identifiable {
    let exercise: ExerciseLoadKey
    let exerciseName: String
    let workoutID: UUID
    let level: Int
    let weight: Int
    let date: Date

    var id: ExerciseLoadKey { exercise }
  }

  let key: ExerciseLoadKey
  let name: String
  let attempts: [Attempt]
  let period: LoadPeriod?
  let level: Int?
  let levelGains: [LevelGain]
  let lastGain: Date?
  let nextCheckIn: Date?
  let lastAnswer: Date?

  var latestAttempt: Attempt? {
    attempts.last { $0.sets.contains { $0.actual != .unreached } }
  }

  var currentMilestone: [Int]? {
    guard let period, let latestAttempt else { return nil }
    return bestRung(weight: period.weight, setCount: latestAttempt.sets.count)
  }

  func bestRung(weight: Int?, setCount: Int) -> [Int]? {
    guard let period, period.weight == weight else { return nil }
    let complete = matchingAttempts(for: period, setCount: setCount)
      .compactMap(\.complete).filter { $0.weight == period.weight }
    return ProgressionLadder.rungs(for: setCount).last { rung in
      complete.contains { $0.meets(rung) }
    }
  }

  init(key: ExerciseLoadKey, attempts: [Attempt], answeredAt: Date?, calendar: Calendar) {
    self.key = key
    lastAnswer = answeredAt
    name = attempts.last?.sets.first?.planned.exerciseName ?? key.exerciseID
    self.attempts = attempts

    let positive = attempts.flatMap(\.sets).filter { $0.actual.performance?.isPositive == true }
      .sorted { ($0.performedAt ?? .distantPast) < ($1.performedAt ?? .distantPast) }
    if let latest = positive.last, let lastUsed = latest.performedAt {
      let weight = latest.actual.performance?.weightHundredths
      let streak = positive.reversed().prefix { $0.actual.performance?.weightHundredths == weight }
      period = LoadPeriod(
        weight: weight, since: streak.last?.performedAt ?? lastUsed, lastUsed: lastUsed,
        workouts: Set(streak.map { $0.id.workoutID }).count)
    } else {
      period = nil
    }

    let baseline = positive.first?.performedAt
    var earnedWeight = positive.first?.actual.performance?.weightHundredths
    var gains: [LevelGain] = []
    var lastGain: Date?
    var totals: [PerformanceKey: Decimal] = [:]

    for attempt in attempts {
      guard let performance = attempt.complete, performance.reps.contains(where: { $0 > 0 })
      else { continue }
      let comparison = PerformanceKey(weight: performance.weight, count: performance.reps.count)
      let total = performance.reps.reduce(Decimal.zero) { $0 + Decimal($1) }
      if let best = totals[comparison], total > best {
        lastGain = max(lastGain ?? .distantPast, performance.date)
      }
      totals[comparison] = max(total, totals[comparison] ?? .zero)

      if let weight = performance.weight, let previous = earnedWeight, weight > previous,
        performance.reps.allSatisfy({ $0 >= 8 })
      {
        earnedWeight = weight
        gains.append(
          LevelGain(
            exercise: key, exerciseName: name, workoutID: attempt.id, level: gains.count + 2,
            weight: weight, date: performance.date))
        lastGain = max(lastGain ?? .distantPast, performance.date)
      }
    }

    level = baseline.map { _ in 1 + gains.count }
    levelGains = gains
    self.lastGain = lastGain
    nextCheckIn = baseline.flatMap { date in
      let anchor = max(date, answeredAt ?? date, gains.last?.date ?? date)
      return calendar.date(byAdding: .day, value: 14, to: calendar.startOfDay(for: anchor))
    }
  }

  func suggestion(
    weight: Int?, setCount: Int, targets: [Int], dial: DumbbellRange?
  ) -> ProgressionSuggestion {
    guard let period, period.weight == weight else {
      return .keep("Log a set at this load for a suggestion.")
    }
    let matching = matchingAttempts(for: period, setCount: setCount)
    guard let last = matching.last else {
      return .keep("Log this set allocation for a suggestion.")
    }
    guard let latest = last.complete, latest.weight == weight,
      latest.meets(last.sets.map(\.planned.reps))
    else { return .keep("Repeat the current targets after the last attempt.") }

    let ladder = ProgressionLadder.rungs(for: setCount)
    let completed = matching.compactMap(\.complete).filter { $0.weight == weight }
    if let rung = ladder.last, completed.contains(where: { $0.meets(rung) }) {
      guard let weight else { return .repGoalMet }
      guard let dial else { return .dialLimitsNeeded }
      guard dial.contains(weight), weight <= dial.heaviest - DumbbellRange.stepHundredths
      else { return .topSetting }
      return .weight(weight + DumbbellRange.stepHundredths)
    }
    guard let achieved = ladder.lastIndex(where: { rung in completed.contains { $0.meets(rung) } })
    else { return .keep("Build toward eight reps on every assigned set.") }

    let next = zip(targets, ladder[achieved + 1]).map { max($0.0, $0.1) }
    return next == targets ? .keep("Today’s targets already cover the next step.") : .reps(next)
  }

  func hasNewWeightOffer(setCount: Int) -> Bool {
    guard let period, let highest = ProgressionLadder.rungs(for: setCount).last,
      let earned = matchingAttempts(for: period, setCount: setCount).compactMap(\.complete)
        .filter({ $0.weight == period.weight && $0.meets(highest) }).map(\.date).min()
    else { return false }
    return earned > (lastAnswer ?? .distantPast)
  }

  private func matchingAttempts(for period: LoadPeriod, setCount: Int) -> [Attempt] {
    attempts.filter { attempt in
      attempt.sets.count == setCount
        && attempt.sets.contains {
          guard let date = $0.performedAt, date >= period.since else { return false }
          switch $0.actual {
          case .performed(let performance): return performance.weightHundredths == period.weight
          case .skipped: return $0.planned.loadHundredths == period.weight
          case .unreached: return false
          }
        }
    }
  }

  private struct PerformanceKey: Hashable {
    let weight: Int?
    let count: Int
  }
}

struct ProgressionHistory {
  let exercises: [ExerciseLoadKey: ExerciseProgression]

  init(workouts: [LoggedWorkout], calendar: Calendar) {
    var attempts: [ExerciseLoadKey: [ExerciseProgression.Attempt]] = [:]
    var answers: [ExerciseLoadKey: Date] = [:]
    let ordered = workouts.sorted {
      if $0.session.startedAt == $1.session.startedAt {
        return $0.session.id.uuidString < $1.session.id.uuidString
      }
      return $0.session.startedAt < $1.session.startedAt
    }
    for workout in ordered {
      let session = workout.session
      let dates = Dictionary(
        session.pacedSets.map { ($0.id, $0.performedAt) }, uniquingKeysWith: { first, _ in first })
      for (key, sets) in Dictionary(grouping: session.plan.structuredSets, by: \.loadKey) {
        let records = sets.sorted { $0.id.occurrence < $1.id.occurrence }.map {
          ExerciseProgression.SetResult(
            planned: $0, actual: workout.actuals[$0.id] ?? .unreached, performedAt: dates[$0.id])
        }
        attempts[key, default: []].append(
          ExerciseProgression.Attempt(id: session.id, date: session.startedAt, sets: records))
      }
      for answer in session.plan.checkIns ?? [] {
        answers[answer.exercise] = max(answers[answer.exercise] ?? .distantPast, answer.answeredAt)
      }
    }
    exercises = Dictionary(
      uniqueKeysWithValues: attempts.map { key, attempts in
        (
          key,
          ExerciseProgression(
            key: key, attempts: attempts, answeredAt: answers[key], calendar: calendar)
        )
      })
  }
}
