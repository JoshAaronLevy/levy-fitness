import SwiftUI

struct ExerciseSelectionView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var showsWeights = false

  let store: WorkoutSetupStore
  let editEquipment: () -> Void

  private var draft: WorkoutDraft { store.setup.draft }

  var body: some View {
    let allocation = draft.groups.map { draft.allocations(for: $0, in: store.catalog) }
    let count = allocation.flatMap { $0 }.reduce(0) { $0 + $1.setCount }
    let ready = !allocation.isEmpty && allocation.allSatisfy { !$0.isEmpty }

    WorkoutSetupPage {
      WorkoutHero(
        title: "Build your lineup",
        subtitle: count == 1 ? "1 working set" : "\(count) working sets",
        symbol: "list.bullet", color: WorkoutStyle.mint)

      SetupSaveNotice(store: store)

      ForEach(draft.groups) { group in
        groupSection(group)
      }
    } bottom: {
      Button("Set weights") {
        if store.showsSaveError { store.save() }
        if !store.showsSaveError { showsWeights = true }
      }
      .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.mint, symbol: "arrow.right"))
      .disabled(!ready)
    }
    .navigationTitle("Exercises")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(isPresented: $showsWeights) {
      WorkoutWeightsView(store: store)
    }
  }

  private func groupSection(_ group: MuscleGroup) -> some View {
    let options = draft.options(for: group, in: store.catalog)
    let allocation = draft.allocations(for: group, in: store.catalog)
    let setCount = allocation.reduce(0) { $0 + $1.setCount }

    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        WorkoutSymbol(name: group.workoutSymbol, color: group.workoutColor)
        VStack(alignment: .leading, spacing: 2) {
          Text(group.name)
            .font(.title3.weight(.bold))
            .accessibilityAddTraits(.isHeader)
          Text(setCount == 1 ? "1 set" : "\(setCount) sets")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }

      if options.isEmpty {
        Text("Enable your adjustable dumbbells to include \(group.name.lowercased()).")
          .foregroundStyle(.secondary)
        Button("Edit equipment", action: editEquipment)
          .buttonStyle(.bordered)
          .frame(minHeight: 44)
        removeGroupButton(group)
      } else {
        ForEach(options) { exercise in
          Divider()
          exerciseRow(exercise, allocation: allocation.first { $0.id == exercise.id })
        }

        if group != .legs, allocation.count == 2,
          let extra = allocation.first(where: { $0.setCount == 2 })
        {
          VStack(alignment: .leading, spacing: 0) {
            Text("Extra set")
              .font(.subheadline.weight(.semibold))
              .accessibilityHidden(true)
            Picker(
              "Extra set",
              selection: Binding(
                get: { extra.id },
                set: { id in store.update { $0.draft.extraSetExerciseIDs[group] = id } }
              )
            ) {
              ForEach(allocation) { entry in
                Text(entry.exercise.name).tag(entry.id)
              }
            }
            .labelsHidden()
            .accessibilityLabel("Extra set")
            .frame(minHeight: 44)
          }
          .padding(.horizontal, 12)
          .padding(.top, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(WorkoutStyle.background, in: RoundedRectangle(cornerRadius: 12))
        }

        if allocation.isEmpty {
          Text("Select an exercise or remove this group.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
          removeGroupButton(group)
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .workoutCard()
  }

  private func exerciseRow(_ exercise: Exercise, allocation: WorkoutDraft.Allocation?) -> some View
  {
    let available = exercise.availableLoads(using: draft.equipment)

    return VStack(alignment: .leading, spacing: 4) {
      Toggle(
        isOn: Binding(
          get: { !store.setup.draft.omittedExerciseIDs.contains(exercise.id) },
          set: { included in store.update { $0.draft.include(exercise, included) } }
        )
      ) {
        VStack(alignment: .leading, spacing: 3) {
          Text(exercise.name)
            .font(.subheadline.weight(.semibold))
          if let allocation {
            Text(allocation.setCount == 1 ? "1 set" : "\(allocation.setCount) sets")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
          }
        }
      }
      .frame(minHeight: 44)

      if let allocation {
        Text(exercise.counting.label)
          .font(.caption)
          .foregroundStyle(.secondary)

        if available.count > 1 {
          Picker(
            "Load for \(exercise.name)",
            selection: Binding(
              get: { store.setup.draft.load(for: exercise) ?? allocation.load },
              set: { load in store.update { $0.draft.preferredLoads[exercise.id] = load } }
            )
          ) {
            ForEach(available) { load in
              Text(load.name).tag(load)
            }
          }
          .labelsHidden()
          .frame(minHeight: 44)
        } else {
          Text(allocation.load.name)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(.vertical, 4)
  }

  private func removeGroupButton(_ group: MuscleGroup) -> some View {
    Button("Remove group") {
      store.update { $0.draft.toggleGroup(group) }
      if store.setup.draft.groups.isEmpty { dismiss() }
    }
    .frame(minHeight: 44)
    .accessibilityLabel("Remove \(group.name)")
  }
}
