import SwiftUI
import SwiftData

/// Workouts tab: the active Claude plan, weekly check-in and history.
struct WorkoutsView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutPlan> { $0.isActive == true }, sort: \WorkoutPlan.createdAt, order: .reverse)
    private var activePlans: [WorkoutPlan]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]

    @State private var vm = WorkoutPlanViewModel()
    @State private var confirmingRegenerate = false
    @State private var activeSession: WorkoutSession?
    @State private var hasKey = KeychainService.hasAPIKey

    private var storedPlan: WorkoutPlan? { activePlans.first }

    var body: some View {
        NavigationStack {
            Group {
                if let stored = storedPlan, let plan = stored.plan {
                    planList(stored: stored, plan: plan)
                } else {
                    emptyState
                }
            }
            .navigationTitle("Workouts")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        NavigationLink { WorkoutHistoryView(units: profile.unitSystem) } label: {
                            Label("History", systemImage: "clock.arrow.circlepath")
                        }
                        if storedPlan != nil {
                            Button { confirmingRegenerate = true } label: {
                                Label("Regenerate plan", systemImage: "arrow.clockwise")
                            }
                            .disabled(vm.isWorking || !hasKey)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .overlay {
                if vm.isWorking { WorkingOverlay(text: vm.statusText) }
            }
            .alert("Something went wrong", isPresented: Binding(get: { vm.errorMessage != nil },
                                                                set: { if !$0 { vm.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(vm.errorMessage ?? "")
            }
            .confirmationDialog("Replace your current plan with a new one?", isPresented: $confirmingRegenerate,
                                titleVisibility: .visible) {
                Button("Regenerate") { Task { await vm.generate(context: context, profile: profile, weightTrend: weightTrend) } }
            }
            .sheet(isPresented: Binding(get: { vm.proposal != nil }, set: { if !$0 { vm.proposal = nil } })) {
                if let proposal = vm.proposal {
                    PlanProposalView(plan: proposal, units: profile.unitSystem,
                                     onAccept: { vm.acceptProposal(context: context) },
                                     onDiscard: { vm.proposal = nil })
                }
            }
            .fullScreenCover(item: $activeSession) { session in
                WorkoutSessionView(session: session, units: profile.unitSystem)
            }
            .onAppear { hasKey = KeychainService.hasAPIKey }
        }
    }

    /// Filled in by Phase 4 from logged body weight.
    private var weightTrend: String? { WeightTrend.summary(context: context) }

    // MARK: Empty state

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No plan yet", systemImage: "figure.strengthtraining.traditional")
        } description: {
            if hasKey {
                Text("Claude will build a week of training for your goal (\(profile.goalType.label.lowercased())), equipment and \(profile.trainingDaysPerWeek)-day schedule.")
            } else {
                Text("Add your Anthropic API key in Settings → Claude API to generate plans.")
            }
        } actions: {
            Button {
                Task { await vm.generate(context: context, profile: profile, weightTrend: weightTrend) }
            } label: {
                Label("Generate my plan", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!hasKey || vm.isWorking)
        }
    }

    // MARK: Plan

    private func planList(stored: WorkoutPlan, plan: WeeklyPlan) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(plan.planName).font(.title3.bold())
                    Text(plan.summary).font(.subheadline).foregroundStyle(.secondary)
                    if stored.source == "adjusted" && !plan.changesFromLastWeek.isEmpty {
                        Label(plan.changesFromLastWeek, systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption)
                            .foregroundStyle(.purple)
                    }
                }
                .padding(.vertical, 4)
            }

            if stored.isDueForAdjustment {
                Section {
                    Button {
                        Task { await vm.proposeAdjustment(context: context, profile: profile, weightTrend: weightTrend) }
                    } label: {
                        HStack {
                            Image(systemName: "calendar.badge.checkmark").font(.title2)
                            VStack(alignment: .leading) {
                                Text("Weekly check-in ready").font(.headline)
                                Text("Adjust next week from your logged lifts, weight trend and adherence.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(!hasKey || vm.isWorking)
                }
            }

            Section("This week") {
                ForEach(plan.days.sorted { dayOrder($0.weekday) < dayOrder($1.weekday) }) { day in
                    NavigationLink {
                        PlanDayDetailView(day: day, plan: stored, units: profile.unitSystem) { session in
                            activeSession = session
                        }
                    } label: {
                        PlanDayRow(day: day, status: status(for: day))
                    }
                }
            }

            if !plan.progressionNotes.isEmpty {
                Section("How to progress") {
                    Text(plan.progressionNotes).font(.subheadline)
                }
            }

            if let inProgress = sessions.first(where: { !$0.isCompleted }) {
                Section {
                    Button {
                        activeSession = inProgress
                    } label: {
                        Label("Resume \(inProgress.title)", systemImage: "play.circle.fill")
                    }
                }
            }
        }
    }

    /// Orders weekdays starting from the locale's first weekday.
    private func dayOrder(_ weekday: Int) -> Int {
        (weekday - Calendar.current.firstWeekday + 7) % 7
    }

    private func status(for day: PlanDay) -> PlanDayRow.Status {
        let cal = Calendar.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let doneThisWeek = sessions.contains { $0.isCompleted && $0.weekday == day.weekday && $0.startedAt >= weekStart }
        if doneThisWeek { return .done }
        if cal.component(.weekday, from: .now) == day.weekday { return .today }
        return .upcoming
    }
}

struct PlanDayRow: View {
    enum Status { case done, today, upcoming }
    let day: PlanDay
    let status: Status

    var body: some View {
        HStack(spacing: 12) {
            Text(day.shortWeekdayName.uppercased())
                .font(.caption.bold())
                .frame(width: 42, height: 42)
                .background(status == .today ? Color.accentColor : Color.secondary.opacity(0.15), in: Circle())
                .foregroundStyle(status == .today ? Color.white : Color.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(day.title).font(.headline)
                Text("\(day.exercises.count) exercises · ~\(day.estimatedMinutes) min\(day.conditioning != nil ? " · + conditioning" : "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if status == .done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }
}

struct WorkingOverlay: View {
    let text: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().controlSize(.large)
                Text(text).font(.headline)
                Text("This usually takes under a minute.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

#Preview {
    WorkoutsView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
