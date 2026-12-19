import SwiftUI
import SwiftData

/// Today tab: calories, goals checklist, streak, and activity from Apple Health.
struct TodayView: View {
    let profile: UserProfile
    var health: HealthDataProviding = HealthKitService.shared

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Calendar.current.startOfDay(for: .now)
    @State private var showingAddFood = false
    @State private var vm: TodayViewModel?

    var body: some View {
        NavigationStack {
            TodayContent(day: today, profile: profile, workouts: vm?.workouts ?? [],
                         isSyncing: vm?.isSyncing ?? false, errorMessage: vm?.errorMessage,
                         onLogFood: { showingAddFood = true })
                .id(today)
                .navigationTitle("Today")
                .background(Color.screenBackground)
                .refreshable { await refresh() }
                .sheet(isPresented: $showingAddFood) {
                    AddFoodView(initialMeal: .suggested(), date: .now)
                }
        }
        .task {
            if vm == nil { vm = TodayViewModel(health: health) }
            await refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            // Roll over to the new day if the app was left open overnight.
            today = Calendar.current.startOfDay(for: .now)
            Task { await refresh() }
        }
    }

    private func refresh() async {
        await vm?.refresh(context: context, profile: profile)
    }
}

private struct TodayContent: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query private var logs: [DailyLog]
    @Query(sort: \GoalDefinition.sortOrder) private var goals: [GoalDefinition]
    @Query(filter: #Predicate<DailyLog> { $0.allGoalsMet == true }) private var metLogs: [DailyLog]

    let day: Date
    let profile: UserProfile
    let workouts: [WorkoutSummary]
    let isSyncing: Bool
    let errorMessage: String?
    let onLogFood: () -> Void

    init(day: Date, profile: UserProfile, workouts: [WorkoutSummary], isSyncing: Bool,
         errorMessage: String?, onLogFood: @escaping () -> Void) {
        let range = Calendar.current.dayRange(for: day)
        let start = range.start
        let end = range.end
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end })
        _logs = Query(filter: #Predicate<DailyLog> { $0.dayStart == start })
        self.day = day
        self.profile = profile
        self.workouts = workouts
        self.isSyncing = isSyncing
        self.errorMessage = errorMessage
        self.onLogFood = onLogFood
    }

    private var repo: DailyLogRepository { DailyLogRepository(context: context) }
    private var log: DailyLog? { logs.first }
    private var eaten: MacroTotals { MacroTotals.sum(entries.map(\.macros)) }
    private var bonus: Double {
        CalorieBudget.bonus(activeEnergyKcal: log?.activeEnergyKcal ?? 0, profile: profile)
    }

    private var statuses: [GoalStatus] {
        guard let log else { return [] }
        let ctx = repo.dayContext(for: day, log: log, entries: entries, profile: profile)
        return GoalEvaluator.evaluateAll(goals, in: ctx)
    }

    private var streak: (current: Int, best: Int) {
        var days = Set(metLogs.map(\.dayStart))
        let todayStart = Calendar.current.startOfDay(for: day)
        if GoalEvaluator.allMet(statuses) { days.insert(todayStart) } else { days.remove(todayStart) }
        return (StreakCalculator.current(metDays: days, today: day), StreakCalculator.best(metDays: days))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Text(day.formatted(.dateTime.weekday(.wide).month().day()))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isSyncing { ProgressView().controlSize(.small) }
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                CalorieSummaryCard(eaten: eaten, targets: profile.macroTargets, bonusCalories: bonus)

                StreakCard(current: streak.current, best: streak.best,
                           doneToday: statuses.filter(\.isMet).count, totalToday: statuses.count)

                GoalChecklistCard(statuses: statuses,
                                  waterGlasses: log?.waterGlasses ?? 0,
                                  onToggle: toggle,
                                  onWater: changeWater)

                ActivityCard(steps: log?.steps ?? 0, activeKcal: log?.activeEnergyKcal ?? 0,
                             bonus: bonus, workouts: workouts,
                             manualWorkoutDone: log?.manualWorkoutDone ?? false,
                             isTrainingDay: profile.trainingWeekdays.contains(Calendar.current.component(.weekday, from: day)),
                             onToggleManualWorkout: toggleManualWorkout)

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
        .onChange(of: GoalEvaluator.allMet(statuses)) { _, met in
            log?.allGoalsMet = met
            repo.save()
        }
        .onChange(of: log?.workoutDone ?? false) { _, done in
            // Drop (or restore) today's workout reminder.
            Task { await NotificationService.sync(profile: profile, workoutDoneToday: done) }
        }
    }

    // MARK: Actions

    private func toggle(_ status: GoalStatus) {
        let log = repo.log(for: day)
        if status.goal.kind == .workout {
            log.manualWorkoutDone.toggle()
        } else if status.goal.kind == .water {
            changeWater(status.isMet ? -1 : 1)
            return
        } else {
            log.toggleManual(status.goal)
        }
        repo.save()
    }

    private func changeWater(_ delta: Int) {
        let log = repo.log(for: day)
        log.waterGlasses = max(0, log.waterGlasses + delta)
        repo.save()
    }

    private func toggleManualWorkout() {
        let log = repo.log(for: day)
        log.manualWorkoutDone.toggle()
        repo.save()
    }
}

#Preview {
    TodayView(profile: PreviewData.profile, health: MockHealthData())
        .modelContainer(PreviewData.container)
}
