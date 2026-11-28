import SwiftUI

/// Placeholder until Phase 3 (Claude workout plans and session logging).
struct WorkoutsView: View {
    let profile: UserProfile

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Workout plans are coming in Phase 3",
                                   systemImage: "figure.strengthtraining.traditional",
                                   description: Text("\(profile.trainingDaysPerWeek) days/week · \(profile.sessionMinutes) min · \(profile.equipment.label)"))
                .navigationTitle("Workouts")
        }
    }
}

#Preview {
    WorkoutsView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
