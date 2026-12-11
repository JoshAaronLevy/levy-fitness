import Foundation
import SwiftData
import SwiftUI

struct WorkoutWeightsView: View {
  @Environment(\.locale) private var locale
  @Query private var equipmentProfiles: [EquipmentProfile]
  @Query(sort: \WorkoutLogRecord.startedAt, order: .reverse) private var workoutRecords:
    [WorkoutLogRecord]
  @Query(sort: [
    SortDescriptor(\SubmittedWorkoutSet.performedAt, order: .reverse),
    SortDescriptor(\SubmittedWorkoutSet.occurrence, order: .reverse),
  ]) private var loggedSets: [SubmittedWorkoutSet]

  @State private var showsPreview = false
  @State private var showsDialSettings = false
  let store: WorkoutSetupStore

  var body: some View {
    let draft = store.setup.draft
    let planning = draft.planning ?? WorkoutPlanningDraft()
    let workouts = workoutRecords.compactMap { $0.decodedWorkout() }
    let groups = prescriptions(
      draft: draft, planning: planning, rememberedTargets: savedTargets(from: workouts))
    let calendar = store.setup.progressionCalendar
    let history = ProgressionHistory(workouts: workouts, calendar: calendar)
    let offers = checkIns(for: groups, planning: planning, history: history, now: .now)
    let sets = makeSets(groups: groups, workoutID: planning.workoutID)
    let duration = sets.flatMap { WorkoutTiming.standard.duration(of: $0) }

    WorkoutSetupPage {
      WorkoutHero(
        title: "Dial it in",
        subtitle:
          "Your previous weights fill in here. Adjust today’s weights and reps before you start.",
        symbol: "slider.horizontal.3", color: WorkoutStyle.gold)

      SetupSaveNotice(store: store)
      WorkoutCheckInsView(offers: offers, choose: answer) { showsDialSettings = true }

      ForEach(groups) { group in
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 10) {
            WorkoutSymbol(name: group.id.workoutSymbol, color: group.id.workoutColor)
            Text(group.id.name)
              .font(.title3.weight(.bold))
              .accessibilityAddTraits(.isHeader)
          }
          ForEach(group.exercises, id: \.allocation.id) { exercise in
            WeightAndRepCard(
              prescription: exercise, progress: history.exercises[exercise.allocation.loadKey],
              calendar: calendar
            ) { edit in
              store.update { $0.draft.editTargets(for: exercise.allocation.loadKey, edit) }
            }
          }
        }
      }

      if sets != nil && duration == nil {
        Label(
          "Use smaller rep targets to preview this workout.", systemImage: "exclamationmark.circle"
        )
        .foregroundStyle(.secondary)
      }
    } bottom: {
      Button("Choose mode") {
        if let sets { openPreview(using: planning, sets: sets) }
      }
      .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.gold, symbol: "arrow.right"))
      .disabled(duration == nil)
    }
    .navigationTitle("Weights and reps")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(isPresented: $showsPreview) {
      WorkoutPreviewView(store: store)
    }
    .sheet(isPresented: $showsDialSettings) {
      EquipmentSettingsView()
    }
  }

  private var dial: DumbbellRange? {
    guard let profile = equipmentProfiles.first else { return nil }
    return DumbbellRange(
      lightestHundredths: profile.lightestDumbbellHundredths,
      heaviestHundredths: profile.heaviestDumbbellHundredths)
  }

  private struct GroupPrescription: Identifiable {
    let id: MuscleGroup
    let exercises: [WorkoutPrescription]
  }

  private func savedTargets(from workouts: [LoggedWorkout]) -> [ExerciseLoadKey:
    WorkoutExerciseTargets]
  {
    var targets = store.setup.lastStartedTargets ?? [:]
    for workout in workouts {
      targets.merge(workout.session.plan.exerciseTargets) { remembered, _ in remembered }
    }
    return targets
  }

  private func prescriptions(
    draft: WorkoutDraft, planning: WorkoutPlanningDraft,
    rememberedTargets: [ExerciseLoadKey: WorkoutExerciseTargets]
  ) -> [GroupPrescription] {
    let history = Dictionary(grouping: loggedSets.filter(\.hasPositivePerformance)) {
      HistoryKey(exerciseID: $0.exerciseID, basisID: $0.basisID)
    }
    let dial = dial
    return draft.groups.map { group in
      let exercises = draft.allocations(for: group, in: store.catalog).map { allocation in
        let key = allocation.loadKey
        return WorkoutPrescription(
          allocation: allocation, edits: planning.entries[key],
          rememberedTargets: rememberedTargets[key],
          history: history[HistoryKey(exerciseID: key.exerciseID, basisID: key.basis.rawValue)]
            ?? [],
          dial: dial, locale: locale)
      }
      return GroupPrescription(id: group, exercises: exercises)
    }
  }

  private struct HistoryKey: Hashable {
    let exerciseID: String
    let basisID: String
  }

  private func checkIns(
    for groups: [GroupPrescription], planning: WorkoutPlanningDraft, history: ProgressionHistory,
    now: Date
  ) -> [WorkoutCheckInOffer] {
    groups.flatMap { group in
      let targets = group.exercises.flatMap { exercise in
        (1...exercise.allocation.setCount).map { exercise.reps(for: $0) }
      }
      let entered = targets.compactMap { $0 }
      let groupTargets = targets.count == 3 && entered.count == 3 ? entered : nil
      let template = ProgressionLadder.rungs(for: 3)
      let preferredSlot =
        template.contains(entered)
        ? nextGroupSlot(for: group, targets: entered, history: history, ladder: template) : nil

      var slot = 0
      var offers: [WorkoutCheckInOffer] = []
      for exercise in group.exercises {
        let count = exercise.allocation.setCount
        let slots = slot..<(slot + count)
        slot += count
        let key = exercise.allocation.loadKey
        guard let progress = history.exercises[key], let checkDate = progress.nextCheckIn else {
          continue
        }
        let due = now >= checkDate
        let ownTargets = targets[slots].compactMap { $0 }
        let suggestion: ProgressionSuggestion
        if ownTargets.count == count {
          suggestion = progress.suggestion(
            weight: exercise.weight, setCount: count, targets: ownTargets, dial: exercise.dial)
        } else {
          suggestion = .keep("Enter today’s rep targets to see a suggestion.")
        }
        let saved = planning.checkIns?[key].flatMap { $0.setCount == count ? $0 : nil }
        let showEarlyOffer: Bool
        let replacements: [Int]?
        switch suggestion {
        case .weight:
          showEarlyOffer = progress.hasNewWeightOffer(setCount: count)
          replacements = Array(repeating: 8, count: count)
        case .reps(let reps):
          showEarlyOffer = false
          replacements = reps
        case .repGoalMet, .topSetting, .dialLimitsNeeded:
          showEarlyOffer = true
          replacements = nil
        case .keep:
          showEarlyOffer = false
          replacements = nil
        }
        guard due || saved != nil || showEarlyOffer else { continue }

        var preview = groupTargets
        if let replacements { preview?.replaceSubrange(slots, with: replacements) }
        let preferred: Bool
        if case .reps = suggestion, let preferredSlot {
          preferred = due && slots.contains(preferredSlot)
        } else {
          preferred = false
        }
        offers.append(
          WorkoutCheckInOffer(
            progress: progress, setCount: count, suggestion: suggestion, decision: saved,
            due: due, preferred: preferred, group: group.id, groupTargets: groupTargets,
            proposedGroupTargets: preview))
      }
      return offers
    }
  }

  private func nextGroupSlot(
    for group: GroupPrescription, targets: [Int], history: ProgressionHistory, ladder: [[Int]]
  ) -> Int? {
    let earned: [Int] = group.exercises.flatMap { exercise in
      let count = exercise.allocation.setCount
      return history.exercises[exercise.allocation.loadKey]?.bestRung(
        weight: exercise.weight, setCount: count) ?? Array(repeating: 0, count: count)
    }
    let current = zip(targets, earned).map { max($0.0, $0.1) }
    for rung in ladder {
      if let slot = current.indices.first(where: { current[$0] < rung[$0] }) { return slot }
    }
    return nil
  }

  private func answer(_ offer: WorkoutCheckInOffer, choice: ProgressionCheckIn.Choice) {
    guard offer.decision == nil, choice == .keep || offer.suggestion.isIncrease else { return }
    store.update { setup in
      var planning = setup.draft.planning ?? WorkoutPlanningDraft()
      var answers = planning.checkIns ?? [:]
      var entry = planning.entries[offer.id, default: WorkoutPlanningDraft.Entry()]
      if choice == .advance {
        switch offer.suggestion {
        case .weight(let weight):
          entry.weightText = DumbbellRange.display(weight, locale: locale)
          entry.repTexts = Dictionary(uniqueKeysWithValues: (1...offer.setCount).map { ($0, "8") })
        case .reps(let reps):
          for (index, target) in reps.enumerated() { entry.repTexts[index + 1] = String(target) }
        default:
          return
        }
        planning.entries[offer.id] = entry
      }
      answers[offer.id] = ProgressionCheckIn(
        exercise: offer.id, setCount: offer.setCount, answeredAt: .now, choice: choice)
      planning.checkIns = answers
      setup.draft.planning = planning
    }
  }

  private func makeSets(groups: [GroupPrescription], workoutID: UUID) -> [PlannedSet]? {
    guard !groups.isEmpty else { return nil }
    var sets: [PlannedSet] = []
    for group in groups {
      guard !group.exercises.isEmpty else { return nil }
      var groupSlot = 1
      for exercise in group.exercises {
        guard let planned = exercise.sets(workoutID: workoutID, startingAt: groupSlot) else {
          return nil
        }
        sets.append(contentsOf: planned)
        groupSlot += planned.count
      }
    }
    return sets
  }

  private func openPreview(using planning: WorkoutPlanningDraft, sets: [PlannedSet]) {
    let draft = store.setup.draft
    if var preview = planning.preview, preview.matches(draft: draft, sets: sets),
      let duration = preview.timing.duration(of: sets)
    {
      let answers = planning.answeredCheckIns(for: sets)
      if (preview.checkIns ?? []) != answers || preview.estimatedMilliseconds != duration {
        preview.checkIns = answers
        preview.estimatedMilliseconds = duration
        var updated = planning
        updated.preview = preview
        store.update { $0.draft.planning = updated }
      } else if store.showsSaveError {
        store.save()
      }
    } else if let preview = WorkoutPlan(
      id: planning.workoutID, mode: planning.preview?.mode ?? .structured, draft: draft, sets: sets)
    {
      var updated = planning
      updated.preview = preview
      store.update { $0.draft.planning = updated }
    } else {
      return
    }
    showsPreview = !store.showsSaveError
  }
}

private struct WeightAndRepCard: View {
  @Environment(\.locale) private var locale

  let prescription: WorkoutPrescription
  let progress: ExerciseProgression?
  let calendar: Calendar
  let edit: ((inout WorkoutPlanningDraft.Entry) -> Void) -> Void

  private var exercise: Exercise { prescription.allocation.exercise }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(exercise.name)
        .font(.title3.weight(.bold))
        .accessibilityAddTraits(.isHeader)
      if let level = progress?.level {
        Label("Level \(level)", systemImage: "star.fill")
          .font(.caption.weight(.bold))
          .foregroundStyle(WorkoutStyle.plum)
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(exercise.group.workoutColor, in: Capsule())
      }
      historySummary

      if prescription.usesDumbbells {
        weightEntry
      } else {
        Text("Bodyweight")
          .font(.subheadline.weight(.semibold))
      }

      ForEach(1...prescription.allocation.setCount, id: \.self) { occurrence in
        repEntry(occurrence)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .workoutCard()
  }

  @ViewBuilder
  private var historySummary: some View {
    if let period = progress?.period {
      let date = ProgressionLabels.day(period.lastUsed, calendar: calendar, locale: locale)
      let label = prescription.allocation.load.label(weight: period.weight, locale: locale)
      let time = ProgressionLabels.timeAtLoad(since: period.since, now: .now, calendar: calendar)

      VStack(alignment: .leading, spacing: 2) {
        Text("Last used \(label) · \(date)")
        Text(
          "\(time) at this load · \(period.workouts) \(period.workouts == 1 ? "workout" : "workouts")"
        )
      }
      .font(.subheadline)
      .foregroundStyle(.secondary)
    } else {
      Text(prescription.rememberedTargets == nil ? "First workout" : "No completed sets yet")
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
  }

  private var weightEntry: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(
        prescription.allocation.load == .perDumbbell
          ? "Weight per dumbbell (lb)" : "Shared dumbbell weight (lb)"
      )
      .font(.subheadline.weight(.semibold))

      HStack(spacing: 8) {
        TextField(
          "Enter lb",
          text: Binding(
            get: { prescription.weightText },
            set: { value in edit { $0.weightText = value } }
          )
        )
        .keyboardType(.decimalPad)
        .font(WorkoutStyle.numberFont)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(WorkoutStyle.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(WorkoutStyle.outline, lineWidth: 1)
            .allowsHitTesting(false)
        }
        .accessibilityLabel("Weight in pounds for \(exercise.name)")

        if let dial = prescription.dial {
          let weight = prescription.weight
          if let weight {
            stepButton(
              symbol: "minus", title: "Decrease weight",
              to: weight > dial.lightest ? weight - DumbbellRange.stepHundredths : nil)
            stepButton(
              symbol: "plus", title: "Increase weight",
              to: weight < dial.heaviest ? weight + DumbbellRange.stepHundredths : nil)
          } else {
            stepButton(symbol: "plus", title: "Use lightest dial setting", to: dial.lightest)
          }
        }
      }

      if prescription.usesRememberedWeight {
        Text(
          prescription.weight != nil
            ? "Saved from your previous workout."
            : "Choose a dial setting to replace your saved weight."
        )
        .font(.caption)
        .foregroundStyle(prescription.weight != nil ? Color.secondary : .red)
      }

      if let dial = prescription.dial {
        let low = DumbbellRange.display(dial.lightest, locale: locale)
        let high = DumbbellRange.display(dial.heaviest, locale: locale)
        Text("Dial settings: \(low)–\(high) lb in 5 lb steps")
          .font(.caption)
          .foregroundStyle(
            prescription.weightText.isEmpty || prescription.weight != nil ? Color.secondary : .red)
      } else if !prescription.weightText.isEmpty && prescription.weight == nil {
        Text("Enter a positive weight with up to two decimal places.")
          .font(.caption)
          .foregroundStyle(.red)
      }
    }
  }

  private func stepButton(symbol: String, title: String, to weight: Int?) -> some View {
    Button {
      if let weight { edit { $0.weightText = DumbbellRange.display(weight, locale: locale) } }
    } label: {
      Image(systemName: symbol)
        .font(.subheadline.weight(.bold))
        .foregroundStyle(weight == nil ? Color.secondary : WorkoutStyle.plum)
        .frame(width: 44, height: 44)
        .background(
          weight == nil ? WorkoutStyle.background : exercise.group.workoutColor,
          in: RoundedRectangle(cornerRadius: 12))
    }
    .buttonStyle(.plain)
    .disabled(weight == nil)
    .opacity(weight == nil ? 0.4 : 1)
    .accessibilityLabel(title)
  }

  private func repEntry(_ occurrence: Int) -> some View {
    let label = exercise.counting.cyclesPerRep == 2 ? "Reps per side" : "Reps"
    return VStack(alignment: .leading, spacing: 4) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Set \(occurrence)")
            .font(.subheadline.weight(.semibold))
          Text(label)
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Spacer()
        TextField(
          label,
          text: Binding(
            get: { prescription.repText(for: occurrence) },
            set: { value in edit { $0.repTexts[occurrence] = value } }
          )
        )
        .keyboardType(.numberPad)
        .font(WorkoutStyle.numberFont)
        .multilineTextAlignment(.trailing)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .frame(maxWidth: 90)
        .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("\(exercise.name), set \(occurrence), \(label)")
      }

      if prescription.reps(for: occurrence) == nil {
        Text("Enter a positive whole number.")
          .font(.caption)
          .foregroundStyle(.red)
      }
    }
    .padding(.leading, 12)
    .padding(.trailing, 6)
    .padding(.vertical, 6)
    .background(WorkoutStyle.background, in: RoundedRectangle(cornerRadius: 14))
  }
}
