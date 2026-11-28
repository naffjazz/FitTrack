import SwiftUI

/// Placeholder until Phase 4 (weight chart and weekly summary).
struct ProgressTabView: View {
    let profile: UserProfile

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Progress charts are coming in Phase 4",
                                   systemImage: "chart.line.uptrend.xyaxis",
                                   description: Text("Goal: \(Units.formatWeight(kg: profile.goalWeightKg, units: profile.unitSystem)) by \(profile.targetDate.formatted(date: .abbreviated, time: .omitted))"))
                .navigationTitle("Progress")
        }
    }
}

#Preview {
    ProgressTabView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
