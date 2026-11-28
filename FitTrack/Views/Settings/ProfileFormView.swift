import SwiftUI

/// Profile and goal inputs with a live preview of the calorie and macro targets.
/// Used by onboarding and by Settings → Profile & goals.
struct ProfileFormView: View {
    @Bindable var vm: ProfileFormViewModel
    @State private var showDetails = false

    private var unitsBinding: Binding<UnitSystem> {
        Binding(get: { vm.units }, set: { vm.setUnits($0) })
    }

    private var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    var body: some View {
        Group {
            Section {
                Picker("Units", selection: unitsBinding) {
                    Text("lb / ft").tag(UnitSystem.imperial)
                    Text("kg / cm").tag(UnitSystem.metric)
                }
                .pickerStyle(.segmented)
            }

            Section("About you") {
                LabeledContent("Age") {
                    TextField("Years", text: $vm.ageText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                Picker("Sex", selection: $vm.sex) {
                    ForEach(Sex.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                if vm.units == .metric {
                    LabeledContent("Height") {
                        HStack {
                            TextField("cm", text: $vm.heightCmText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                            Text("cm").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    LabeledContent("Height") {
                        HStack(spacing: 4) {
                            Picker("Feet", selection: $vm.heightFeet) {
                                ForEach(4...7, id: \.self) { Text("\($0) ft").tag($0) }
                            }
                            Picker("Inches", selection: $vm.heightInches) {
                                ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
                            }
                        }
                        .labelsHidden()
                    }
                }

                weightField("Current weight", text: $vm.weightText)
            }

            Section("Goal") {
                Picker("Goal", selection: $vm.goalType) {
                    ForEach(GoalType.allCases) { Text($0.label).tag($0) }
                }
                weightField("Goal weight", text: $vm.goalWeightText)
                DatePicker("Target date", selection: $vm.targetDate, in: tomorrow..., displayedComponents: .date)
            }

            Section {
                Picker("Activity level", selection: $vm.activity) {
                    ForEach(ActivityLevel.allCases) { level in
                        VStack(alignment: .leading) {
                            Text(level.label)
                            Text(level.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(level)
                    }
                }
                .pickerStyle(.navigationLink)
                Picker("Experience", selection: $vm.experience) {
                    ForEach(TrainingExperience.allCases) { Text($0.label).tag($0) }
                }
            } header: {
                Text("Activity")
            } footer: {
                Text("Pick your activity level outside of logged workouts. Apple Watch calories are added back separately.")
            }

            Section("Training") {
                Picker("Equipment", selection: $vm.equipment) {
                    ForEach(Equipment.allCases) { Text($0.label).tag($0) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Training days (\(vm.trainingWeekdays.count)/week)")
                    WeekdayPicker(selection: $vm.trainingWeekdays)
                }
                .padding(.vertical, 4)
                Stepper("Session length: \(vm.sessionMinutes) min", value: $vm.sessionMinutes, in: 15...120, step: 5)
            }

            resultsSection
        }
    }

    // MARK: Results

    @ViewBuilder
    private var resultsSection: some View {
        if let plan = vm.plan {
            Section {
                LabeledContent("Daily calories") {
                    Text("\(plan.calorieTarget) kcal").font(.headline).monospacedDigit()
                }
                HStack {
                    macroPill("Protein", plan.proteinG, .blue)
                    macroPill("Carbs", plan.carbsG, .orange)
                    macroPill("Fat", plan.fatG, .pink)
                }
                LabeledContent("Planned pace") {
                    Text(paceText(plan.plannedKgPerWeek))
                }
                DisclosureGroup("How this is calculated", isExpanded: $showDetails) {
                    LabeledContent("BMR (Mifflin-St Jeor)", value: "\(Int(plan.bmr)) kcal")
                    LabeledContent("TDEE (× \(vm.activity.multiplier.formatted()))", value: "\(Int(plan.tdee)) kcal")
                    Text("Weight change is capped at 1% of body weight per week when losing and 0.25–0.5% when gaining. Calories never go below \(vm.sex.calorieFloor) kcal. Protein is 1.6–2.2 g/kg depending on your goal, fat is about 27% of calories, and carbs fill the rest.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Your daily targets")
            }

            if !vm.warnings.isEmpty {
                Section {
                    ForEach(vm.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                    if plan.suggestedTargetDate != nil {
                        Button("Use suggested date") { vm.applySuggestedDate() }
                    }
                }
            }
        } else {
            Section("Your daily targets") {
                ForEach(vm.validationErrors, id: \.self) { Text($0).foregroundStyle(.secondary) }
            }
        }
    }

    private func weightField(_ label: String, text: Binding<String>) -> some View {
        LabeledContent(label) {
            HStack {
                TextField(vm.units.weightUnit, text: text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(vm.units.weightUnit).foregroundStyle(.secondary)
            }
        }
    }

    private func macroPill(_ label: String, _ grams: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(grams)g").font(.headline).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
    }

    private func paceText(_ kgPerWeek: Double) -> String {
        if abs(kgPerWeek) < 0.01 { return "Maintain" }
        let amount = Units.formatWeight(kg: abs(kgPerWeek), units: vm.units, decimals: 2)
        return "\(kgPerWeek < 0 ? "−" : "+")\(amount)/week"
    }
}

#Preview {
    NavigationStack {
        Form { ProfileFormView(vm: ProfileFormViewModel(profile: PreviewData.profile)) }
    }
    .modelContainer(PreviewData.container)
}
