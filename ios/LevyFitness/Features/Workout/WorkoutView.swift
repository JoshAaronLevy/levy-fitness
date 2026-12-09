import SwiftUI

struct WorkoutView: View {
  @State private var showsSettings = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        Text("Choose muscle groups")
          .font(WorkoutStyle.headingFont)
          .accessibilityAddTraits(.isHeader)

        VStack(alignment: .leading, spacing: 12) {
          Image(systemName: "dumbbell")
            .font(.title2)
            .foregroundStyle(WorkoutStyle.ink)
            .frame(width: 48, height: 48)
            .background(WorkoutStyle.mint, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)

          Text("No exercises yet")
            .font(.headline)

          Text("You can enter your dumbbell weights in Settings.")
            .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WorkoutStyle.surface, in: RoundedRectangle(cornerRadius: 24))
      }
      .padding(24)
      .frame(maxWidth: 560)
      .frame(maxWidth: .infinity)
    }
    .background(WorkoutStyle.background.ignoresSafeArea())
    .safeAreaInset(edge: .bottom) {
      Button {
        showsSettings = true
      } label: {
        Label("Settings", systemImage: "gearshape")
      }
      .buttonStyle(WorkoutActionStyle())
      .frame(maxWidth: 512)
      .padding(.horizontal, 24)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
      .background(WorkoutStyle.background)
    }
    .sheet(isPresented: $showsSettings) {
      EquipmentSettingsView()
    }
  }
}
