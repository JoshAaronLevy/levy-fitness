import SwiftUI

struct WorkoutView: View {
  @Environment(WorkoutPlayer.self) private var player
  @Environment(\.locale) private var locale
  let store: WorkoutSetupStore

  @State private var sheet: WorkoutSheet?
  @State private var showsExercises = false
  @State private var asksToStartFresh = false

  private var draft: WorkoutDraft { store.setup.draft }

  private var orderedGroups: [MuscleGroup] {
    draft.groups + MuscleGroup.allCases.filter { !draft.groups.contains($0) }
  }

  var body: some View {
    NavigationStack {
      WorkoutSetupPage {
        Text("Choose muscle groups")
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)

        SetupSaveNotice(store: store)

        if !player.earnedLevels.isEmpty {
          WorkoutResultPanel(title: "Workout logged") {
            ForEach(player.earnedLevels) { gain in
              let load = gain.exercise.basis.label(weight: gain.weight, locale: locale)
              Label(
                "\(gain.exerciseName) · Level \(gain.level) · \(load)", systemImage: "star.fill"
              )
              .font(.headline)
            }
            Button("Dismiss", action: player.dismissEarnedLevels)
              .frame(minHeight: 44)
          }
        }

        if player.reviewDeferred {
          Button("Resume workout review", systemImage: "list.clipboard", action: player.showReview)
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
        }

        VStack(spacing: 8) {
          ForEach(orderedGroups) { group in
            groupRow(group)
          }
        }

        Button {
          sheet = .equipment
        } label: {
          WorkoutRow(title: "Equipment today") {
            VStack(alignment: .leading, spacing: 2) {
              Text(draft.room.name)
                .font(.subheadline.weight(.semibold))
              Text("\(draft.equipment.count) of \(store.setup.ownedEquipment.count) available")
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.right")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
              .accessibilityHidden(true)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      } bottom: {
        Button("Prepare exercises") { showsExercises = true }
          .buttonStyle(WorkoutActionStyle())
          .disabled(draft.groups.isEmpty)
      }
      .navigationTitle("Workout")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("History", systemImage: "clock.arrow.circlepath") { sheet = .history }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Menu {
            Button("Settings", systemImage: "gearshape") { sheet = .settings }
            Button("New workout", systemImage: "plus") { asksToStartFresh = true }
          } label: {
            Image(systemName: "ellipsis.circle")
              .frame(minWidth: 44, minHeight: 44)
          }
          .accessibilityLabel("Workout options")
        }
      }
      .navigationDestination(isPresented: $showsExercises) {
        ExerciseSelectionView(store: store) { sheet = .equipment }
      }
    }
    .sheet(item: $sheet) { item in
      switch item {
      case .equipment: EquipmentTodayView(store: store)
      case .settings: EquipmentSettingsView()
      case .history: WorkoutHistoryView(store: store)
      }
    }
    .confirmationDialog(
      "Start a new workout?", isPresented: $asksToStartFresh, titleVisibility: .visible
    ) {
      Button("Start fresh", role: .destructive) {
        store.update { $0.startFresh() }
      }
    } message: {
      Text(
        "This clears your current exercise choices and reloads the saved equipment for your room.")
    }
  }

  private func groupRow(_ group: MuscleGroup) -> some View {
    let order = draft.groups.firstIndex(of: group)

    return HStack(spacing: 4) {
      Button {
        store.update { $0.draft.toggleGroup(group) }
      } label: {
        HStack(spacing: 12) {
          Text(group.name)
            .font(.headline)
          Spacer()
          if let order {
            Image(systemName: "checkmark.circle.fill")
              .accessibilityHidden(true)
            Text("\(order + 1)")
              .font(.subheadline.monospacedDigit().weight(.semibold))
              .accessibilityHidden(true)
          } else {
            Image(systemName: "circle")
              .foregroundStyle(.secondary)
              .accessibilityHidden(true)
          }
        }
        .padding(.leading, 16)
        .padding(.trailing, order == nil || draft.groups.count < 2 ? 16 : 4)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(order == nil ? [] : .isSelected)
      .accessibilityValue(order.map { "Group \($0 + 1)" } ?? "")

      if let order, draft.groups.count > 1 {
        Menu {
          if order > 0 {
            Button("Move earlier", systemImage: "arrow.up") {
              store.update { $0.draft.moveGroup(group, by: -1) }
            }
          }
          if order < draft.groups.count - 1 {
            Button("Move later", systemImage: "arrow.down") {
              store.update { $0.draft.moveGroup(group, by: 1) }
            }
          }
        } label: {
          Image(systemName: "arrow.up.arrow.down")
            .font(.subheadline.weight(.semibold))
            .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Reorder \(group.name)")
      }
    }
    .foregroundStyle(order == nil ? Color.primary : WorkoutStyle.ink)
    .tint(order == nil ? Color.accentColor : WorkoutStyle.ink)
    .background(
      order == nil ? WorkoutStyle.surface : WorkoutStyle.mint,
      in: RoundedRectangle(cornerRadius: 16))
  }

  private enum WorkoutSheet: String, Identifiable {
    case equipment, settings, history

    var id: Self { self }
  }
}

struct WorkoutSetupPage<Content: View, Bottom: View>: View {
  @ViewBuilder let content: () -> Content
  @ViewBuilder let bottom: () -> Bottom

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18, content: content)
        .padding(24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }
    .background(WorkoutStyle.background.ignoresSafeArea())
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom) {
      bottom()
        .frame(maxWidth: 512)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(WorkoutStyle.background)
    }
  }
}

struct SetupSaveNotice: View {
  let store: WorkoutSetupStore

  var body: some View {
    if store.showsSaveError {
      VStack(alignment: .leading, spacing: 4) {
        Label("Couldn’t save your setup", systemImage: "exclamationmark.circle")
          .font(.subheadline.weight(.semibold))
        Button("Try saving again", action: store.save)
          .frame(minHeight: 44)
      }
    }
  }
}
