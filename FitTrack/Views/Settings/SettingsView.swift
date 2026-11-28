import SwiftUI
import SwiftData

struct SettingsView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var confirmingReset = false
    @State private var healthMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    NavigationLink {
                        ProfileEditView(profile: profile)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Profile & goals")
                            Text("\(profile.goalType.label) · \(Units.formatWeight(kg: profile.currentWeightKg, units: profile.unitSystem)) → \(Units.formatWeight(kg: profile.goalWeightKg, units: profile.unitSystem))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Picker("Units", selection: $profile.unitSystem) {
                        ForEach(UnitSystem.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Daily targets") {
                    LabeledContent("Calories", value: "\(profile.calorieTarget) kcal")
                    LabeledContent("Protein", value: "\(profile.proteinTargetG) g")
                    LabeledContent("Carbs", value: "\(profile.carbTargetG) g")
                    LabeledContent("Fat", value: "\(profile.fatTargetG) g")
                    LabeledContent("BMR / TDEE", value: "\(Int(profile.bmr)) / \(Int(profile.tdee)) kcal")
                }

                Section("Food") {
                    NavigationLink("Saved foods") { SavedFoodsView() }
                }

                Section("Claude") {
                    NavigationLink {
                        ClaudeSettingsView()
                    } label: {
                        LabeledContent("Claude API", value: KeychainService.hasAPIKey ? "Connected" : "Not set")
                    }
                }

                Section {
                    NavigationLink("Daily goals") { GoalsSettingsView() }
                    Stepper("Water goal: \(profile.waterGoalGlasses) glasses", value: $profile.waterGoalGlasses, in: 1...20)
                    Picker("Glass size", selection: $profile.waterGlassMl) {
                        Text("200 ml (7 oz)").tag(200.0)
                        Text("250 ml (8 oz)").tag(250.0)
                        Text("330 ml (11 oz)").tag(330.0)
                        Text("500 ml (17 oz)").tag(500.0)
                    }
                } header: {
                    Text("Daily goals")
                } footer: {
                    Text("To change the water goal on your checklist, edit its target under Daily goals.")
                }

                Section {
                    Toggle("Add exercise calories to budget", isOn: $profile.addActiveCaloriesToBudget)
                    if profile.addActiveCaloriesToBudget {
                        Picker("Amount added back", selection: $profile.activeCalorieEatBackFraction) {
                            Text("25%").tag(0.25)
                            Text("50%").tag(0.5)
                            Text("75%").tag(0.75)
                            Text("100%").tag(1.0)
                        }
                    }
                } header: {
                    Text("Calorie budget")
                } footer: {
                    Text("Adds part of your Apple Health active energy to the day's calorie target. 50% is a safe default because watch estimates tend to run high.")
                }

                Section {
                    Toggle("Workout reminders", isOn: $profile.workoutRemindersEnabled)
                    if profile.workoutRemindersEnabled {
                        DatePicker("Remind me at", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("On training days, you'll get a notification at this time if no workout has been logged. Open the app after a Watch workout so it can cancel the reminder.")
                }
                .onChange(of: profile.workoutRemindersEnabled) { _, _ in resyncReminders() }
                .onChange(of: profile.workoutReminderHour) { _, _ in resyncReminders() }
                .onChange(of: profile.workoutReminderMinute) { _, _ in resyncReminders() }

                Section {
                    Button("Connect Apple Health") {
                        Task {
                            do {
                                try await HealthKitService.shared.requestAuthorization()
                                healthMessage = "Done. If nothing appeared, access was already decided. Change it in the Settings app → Health → Data Access & Devices → FitTrack."
                            } catch {
                                healthMessage = error.localizedDescription
                            }
                        }
                    }
                    .disabled(!HealthKitService.shared.isAvailable)
                    if let healthMessage {
                        Text(healthMessage).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("FitTrack reads workouts, steps, active energy and body weight. It never writes to Health.")
                }

                Section {
                    Button("Delete all data", role: .destructive) { confirmingReset = true }
                } footer: {
                    Text("Everything is stored only on this iPhone.")
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Delete all FitTrack data?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive, action: resetAll)
            } message: {
                Text("This removes your profile, food log and saved foods. It can't be undone.")
            }
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: profile.workoutReminderHour,
                                  minute: profile.workoutReminderMinute, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            profile.workoutReminderHour = c.hour ?? 18
            profile.workoutReminderMinute = c.minute ?? 0
        }
    }

    private func resyncReminders() {
        let done = DailyLogRepository(context: context).log(for: .now).workoutDone
        Task { await NotificationService.sync(profile: profile, workoutDoneToday: done) }
    }

    private func resetAll() {
        do {
            try context.delete(model: FoodEntry.self)
            try context.delete(model: FoodItem.self)
            try context.delete(model: GoalDefinition.self)
            try context.delete(model: DailyLog.self)
            try context.delete(model: WorkoutSession.self)
            try context.delete(model: WorkoutPlan.self)
            try context.delete(model: WeightEntry.self)
            try context.delete(model: UserProfile.self)
            try context.save()
        } catch {
            print("Reset failed: \(error)")
        }
    }
}

/// Edit the profile; Save recalculates targets.
struct ProfileEditView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var vm: ProfileFormViewModel

    init(profile: UserProfile) {
        self.profile = profile
        _vm = State(initialValue: ProfileFormViewModel(profile: profile))
    }

    var body: some View {
        Form { ProfileFormView(vm: vm) }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Profile & goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if vm.save(into: context, existing: profile) != nil {
                            let done = DailyLogRepository(context: context).log(for: .now).workoutDone
                            Task { await NotificationService.sync(profile: profile, workoutDoneToday: done) }
                            dismiss()
                        }
                    }
                    .disabled(!vm.isValid)
                }
            }
    }
}

/// Manage favorites and recents.
struct SavedFoodsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodItem.name) private var items: [FoodItem]

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView("No saved foods yet", systemImage: "fork.knife",
                                       description: Text("Foods you log by name show up here."))
            }
            ForEach(items) { item in
                HStack {
                    Button { FoodRepository(context: context).toggleFavorite(item) } label: {
                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(item.isFavorite ? .yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading) {
                        Text(item.name)
                        Text("\(Int(item.calories)) kcal · P \(Int(item.proteinG)) · C \(Int(item.carbsG)) · F \(Int(item.fatG))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let repo = FoodRepository(context: context)
                offsets.map { items[$0] }.forEach(repo.deleteSavedFood)
            }
        }
        .navigationTitle("Saved foods")
    }
}

#Preview {
    SettingsView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
