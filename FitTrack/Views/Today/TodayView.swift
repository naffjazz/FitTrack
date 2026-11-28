import SwiftUI
import SwiftData

/// Today tab. Phase 1: calories and macros. Phase 2 adds the goals checklist.
struct TodayView: View {
    let profile: UserProfile
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Calendar.current.startOfDay(for: .now)
    @State private var showingAddFood = false

    var body: some View {
        NavigationStack {
            TodayContent(day: today, profile: profile, onLogFood: { showingAddFood = true })
                .id(today)
                .navigationTitle("Today")
                .background(Color.screenBackground)
                .sheet(isPresented: $showingAddFood) {
                    AddFoodView(initialMeal: .suggested(), date: .now)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // Roll over to the new day if the app was left open overnight.
            if phase == .active { today = Calendar.current.startOfDay(for: .now) }
        }
    }
}

private struct TodayContent: View {
    @Query private var entries: [FoodEntry]
    let profile: UserProfile
    let onLogFood: () -> Void

    init(day: Date, profile: UserProfile, onLogFood: @escaping () -> Void) {
        let range = Calendar.current.dayRange(for: day)
        let start = range.start
        let end = range.end
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end })
        self.profile = profile
        self.onLogFood = onLogFood
    }

    private var eaten: MacroTotals { MacroTotals.sum(entries.map(\.macros)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month().day()))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                CalorieSummaryCard(eaten: eaten, targets: profile.macroTargets)

                VStack(spacing: 14) {
                    ForEach([MacroKind.protein, .carbs, .fat], id: \.self) { kind in
                        MacroBar(kind: kind, eaten: kind.value(in: eaten),
                                 target: kind.value(in: profile.macroTargets))
                    }
                }
                .padding()
                .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))

                Button(action: onLogFood) {
                    Label("Log food", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
    }
}

#Preview {
    TodayView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
