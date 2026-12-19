import SwiftUI
import SwiftData

/// Food tab: pick a day, see totals vs targets, and log by meal.
struct FoodLogView: View {
    let profile: UserProfile
    @State private var day = Date.now
    @State private var addingMeal: MealType?

    var body: some View {
        NavigationStack {
            FoodDayList(day: day, profile: profile) { meal in addingMeal = meal }
                .navigationTitle("Food")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        DayNavigator(day: $day)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { addingMeal = .suggested() } label: {
                            Image(systemName: "plus.circle.fill").font(.title3)
                        }
                        .accessibilityLabel("Add food")
                    }
                }
                .sheet(item: $addingMeal) { meal in
                    AddFoodView(initialMeal: meal, date: logDate)
                }
        }
    }

    /// Now for today; midday for past days so entries land on the right date.
    private var logDate: Date {
        if day.isToday { return .now }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }
}

struct DayNavigator: View {
    @Binding var day: Date

    var body: some View {
        HStack(spacing: 12) {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
            Text(label)
                .font(.headline)
                .frame(minWidth: 110)
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .disabled(day.isToday)
        }
    }

    private var label: String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func shift(_ days: Int) {
        if let d = Calendar.current.date(byAdding: .day, value: days, to: day) { day = d }
    }
}

/// The list for one day. Builds its own @Query so it updates when the day changes.
struct FoodDayList: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query private var logs: [DailyLog]
    let profile: UserProfile
    let onAdd: (MealType) -> Void

    init(day: Date, profile: UserProfile, onAdd: @escaping (MealType) -> Void) {
        let range = Calendar.current.dayRange(for: day)
        let start = range.start
        let end = range.end
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end },
                         sort: \FoodEntry.date)
        _logs = Query(filter: #Predicate<DailyLog> { $0.dayStart == start })
        self.profile = profile
        self.onAdd = onAdd
    }

    var body: some View {
        List {
            Section {
                CalorieSummaryCard(eaten: MacroTotals.sum(entries.map(\.macros)),
                                   targets: profile.macroTargets,
                                   bonusCalories: CalorieBudget.bonus(activeEnergyKcal: logs.first?.activeEnergyKcal ?? 0,
                                                                      profile: profile))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            ForEach(MealType.allCases) { meal in
                let items = entries.filter { $0.meal == meal }
                Section {
                    ForEach(items) { entry in
                        FoodEntryRow(entry: entry)
                    }
                    .onDelete { offsets in
                        let repo = FoodRepository(context: context)
                        offsets.map { items[$0] }.forEach(repo.delete)
                    }
                    Button { onAdd(meal) } label: {
                        Label("Add to \(meal.label.lowercased())", systemImage: "plus")
                            .font(.subheadline)
                    }
                } header: {
                    HStack {
                        Label(meal.label, systemImage: meal.symbol)
                        Spacer()
                        Text("\(Int(items.reduce(0) { $0 + $1.calories })) kcal")
                            .monospacedDigit()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

struct FoodEntryRow: View {
    let entry: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.name).font(.body)
                    if entry.source == "claude" {
                        Image(systemName: "sparkles").font(.caption).foregroundStyle(.purple)
                    }
                }
                Text("P \(Int(entry.proteinG))g · C \(Int(entry.carbsG))g · F \(Int(entry.fatG))g")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(entry.calories.rounded()))")
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
    }
}

#Preview {
    FoodLogView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
