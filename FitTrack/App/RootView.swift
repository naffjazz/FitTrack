import SwiftUI
import SwiftData

/// Shows onboarding until a profile exists, then the main tabs.
struct RootView: View {
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]

    var body: some View {
        if let profile = profiles.first {
            MainTabView(profile: profile)
        } else {
            OnboardingView()
        }
    }
}

struct MainTabView: View {
    let profile: UserProfile

    var body: some View {
        TabView {
            TodayView(profile: profile)
                .tabItem { Label("Today", systemImage: "sun.max") }
            FoodLogView(profile: profile)
                .tabItem { Label("Food", systemImage: "fork.knife") }
            WorkoutsView(profile: profile)
                .tabItem { Label("Workouts", systemImage: "figure.strengthtraining.traditional") }
            ProgressTabView(profile: profile)
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
            SettingsView(profile: profile)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
