import SwiftUI
import SwiftData

struct SettingsView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var confirmingReset = false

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

    private func resetAll() {
        do {
            try context.delete(model: FoodEntry.self)
            try context.delete(model: FoodItem.self)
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
                        if vm.save(into: context, existing: profile) != nil { dismiss() }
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
