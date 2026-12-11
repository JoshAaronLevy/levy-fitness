import SwiftUI

struct WorkoutView: View {
  @Environment(WorkoutPlayer.self) private var player
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var textSize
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
        SetupSaveNotice(store: store)

        if !player.earnedLevels.isEmpty {
          WorkoutPanel(title: "Level up!", symbol: "star.fill", color: WorkoutStyle.gold) {
            ForEach(player.earnedLevels) { gain in
              let load = gain.exercise.basis.label(weight: gain.weight, locale: locale)
              LabeledContent(gain.exerciseName) {
                VStack(alignment: .leading, spacing: 3) {
                  Text("Level \(gain.level)").font(.headline)
                  Text(load).font(.subheadline).foregroundStyle(.secondary)
                }
              }
            }
            Button("Dismiss", action: player.dismissEarnedLevels)
              .frame(minHeight: 44)
          }
        }

        if player.reviewDeferred {
          Button("Resume workout review", systemImage: "list.clipboard", action: player.showReview)
            .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.peach))
        }

        WorkoutHero(
          title: "Choose muscle groups",
          subtitle: "\(draft.groups.count) of \(MuscleGroup.allCases.count) selected",
          symbol: "dumbbell.fill", color: WorkoutStyle.lilac)

        LazyVGrid(
          columns: Array(
            repeating: GridItem(.flexible(), spacing: 12),
            count: textSize >= .xxLarge ? 1 : 2),
          spacing: 12
        ) {
          ForEach(orderedGroups) { group in
            groupTile(group)
          }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: draft.groups)

        equipmentButton
      } bottom: {
        Button("Prepare exercises") { showsExercises = true }
          .buttonStyle(WorkoutActionStyle(accent: WorkoutStyle.lilac, symbol: "arrow.right"))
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
    .tint(WorkoutStyle.link)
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

  private var equipmentButton: some View {
    Button {
      sheet = .equipment
    } label: {
      WorkoutLinkCard(symbol: "dumbbell.fill", color: WorkoutStyle.mint) {
        Text("Equipment today").font(.headline)
        Text(
          "\(draft.room.name) · \(draft.equipment.count) of \(store.setup.ownedEquipment.count) available"
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
      }
    }
    .buttonStyle(.plain)
  }

  private func groupTile(_ group: MuscleGroup) -> some View {
    let order = draft.groups.firstIndex(of: group)
    let reorders = order != nil && draft.groups.count > 1

    return ZStack(alignment: .bottomTrailing) {
      Button {
        store.update { $0.draft.toggleGroup(group) }
      } label: {
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            WorkoutSymbol(
              name: group.workoutSymbol,
              color: order == nil ? group.workoutColor : WorkoutStyle.paper)
            Spacer(minLength: 4)
            if let order {
              Text("\(order + 1)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .padding(6)
                .background(WorkoutStyle.paper, in: Circle())
                .accessibilityHidden(true)
            } else {
              Image(systemName: "plus.circle")
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
          }
          Text(group.name)
            .font(.body.weight(.bold))
            .padding(.trailing, reorders ? 32 : 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 93, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(order == nil ? [] : .isSelected)
      .accessibilityValue(order.map { "Group \($0 + 1)" } ?? "")

      if let order, reorders {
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
            .font(.subheadline.weight(.bold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Reorder \(group.name)")
      }
    }
    .foregroundStyle(order == nil ? Color.primary : WorkoutStyle.plum)
    .tint(order == nil ? WorkoutStyle.link : WorkoutStyle.plum)
    .background(
      order == nil ? WorkoutStyle.surface : group.workoutColor,
      in: RoundedRectangle(cornerRadius: 20)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 20)
        .strokeBorder(order == nil ? WorkoutStyle.outline : WorkoutStyle.plum, lineWidth: 1)
        .allowsHitTesting(false)
    }
  }

  private enum WorkoutSheet: String, Identifiable {
    case equipment, settings, history

    var id: Self { self }
  }
}

struct WorkoutPage<Content: View>: View {
  @ViewBuilder let content: () -> Content

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18, content: content)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }
    .background(WorkoutStyle.background.ignoresSafeArea())
    .scrollDismissesKeyboard(.interactively)
    .tint(WorkoutStyle.link)
  }
}

struct WorkoutSetupPage<Content: View, Bottom: View>: View {
  @ViewBuilder let content: () -> Content
  @ViewBuilder let bottom: () -> Bottom

  var body: some View {
    WorkoutPage(content: content)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        bottom()
          .frame(maxWidth: 520)
          .padding(.horizontal, 20)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity)
          .background(WorkoutStyle.background)
      }
      .tint(WorkoutStyle.link)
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
