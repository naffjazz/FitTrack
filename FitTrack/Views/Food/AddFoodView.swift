import SwiftUI
import SwiftData

/// Fast logging sheet: one tap on a favorite/recent, or type a few numbers.
/// The sheet stays open after logging so multi-item meals are quick.
struct AddFoodView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FoodItem.lastUsedAt, order: .reverse) private var savedFoods: [FoodItem]

    @State private var vm: AddFoodViewModel
    @State private var estimator = MealEstimateViewModel()
    @State private var lastEntry: FoodEntry?
    @State private var logCount = 0
    @FocusState private var focus: Field?

    let date: Date

    enum Field: Hashable { case name, calories, protein, carbs, fat }

    init(initialMeal: MealType, date: Date) {
        _vm = State(initialValue: AddFoodViewModel(meal: initialMeal))
        self.date = date
    }

    private var repo: FoodRepository { FoodRepository(context: context) }
    private var favorites: [FoodItem] { savedFoods.filter(\.isFavorite) }
    private var recents: [FoodItem] { Array(savedFoods.filter { !$0.isFavorite }.prefix(15)) }

    /// Saved foods matching what's typed in the name field.
    private var suggestions: [FoodItem] {
        let query = FoodItem.normalize(vm.name)
        guard query.count >= 2 else { return [] }
        return Array(savedFoods.filter { $0.normalizedName.contains(query) && $0.normalizedName != query }.prefix(4))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Meal", selection: $vm.meal) {
                        ForEach(MealType.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if let name = vm.lastLoggedName {
                    Section {
                        HStack {
                            Label("Logged \(name)", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            Button("Undo", action: undo).font(.subheadline.bold())
                        }
                    }
                }

                if !favorites.isEmpty {
                    Section("Favorites · tap to log") { chipRow(favorites) }
                }
                if !recents.isEmpty {
                    Section("Recent · tap to log") { chipRow(recents) }
                }

                mealEstimateSection

                Section("New food") {
                    TextField("Food name (optional)", text: $vm.name)
                        .focused($focus, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focus = .calories }

                    ForEach(suggestions) { item in
                        Button {
                            vm.fill(from: item)
                            focus = nil
                        } label: {
                            HStack {
                                Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
                                Text(item.name)
                                Spacer()
                                Text("\(Int(item.calories)) kcal").foregroundStyle(.secondary)
                            }
                        }
                        .tint(.primary)
                    }

                    numberField("Calories", text: $vm.caloriesText, unit: "kcal", field: .calories,
                                placeholder: vm.caloriesAreEstimatedFromMacros ? "\(Int(vm.calories)) (from macros)" : "0")
                    numberField("Protein", text: $vm.proteinText, unit: "g", field: .protein)
                    numberField("Carbs", text: $vm.carbsText, unit: "g", field: .carbs)
                    numberField("Fat", text: $vm.fatText, unit: "g", field: .fat)

                    Toggle("Save to favorites", isOn: $vm.saveAsFavorite)
                }

                Section {
                    Button(action: logManual) {
                        Text("Log \(vm.calories > 0 ? "\(Int(vm.calories)) kcal" : "food")")
                            .frame(maxWidth: .infinity)
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!vm.canLog)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .navigationTitle("Add food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Next") { advanceFocus() }
                }
            }
            .sensoryFeedback(.success, trigger: logCount)
        }
        .presentationDetents([.large])
    }

    // MARK: Pieces

    @ViewBuilder
    private var mealEstimateSection: some View {
        Section {
            TextField("e.g. Chipotle bowl with chicken, rice, beans, guac", text: $estimator.mealText, axis: .vertical)
                .lineLimit(1...4)
            Button {
                focus = nil
                Task { await estimator.estimate(into: vm) }
            } label: {
                HStack {
                    Label("Estimate with Claude", systemImage: "sparkles")
                    if estimator.isEstimating { Spacer(); ProgressView() }
                }
            }
            .disabled(!estimator.canEstimate || !KeychainService.hasAPIKey)

            if let estimate = estimator.estimate {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(estimate.items, id: \.self) { item in
                        HStack {
                            Text("\(item.name) (\(item.portion))").font(.caption)
                            Spacer()
                            Text("\(Int(item.calories)) kcal").font(.caption).monospacedDigit()
                        }
                    }
                    Text("Confidence: \(estimate.confidence). \(estimate.notes)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("Check the numbers below, then tap Log.")
                        .font(.caption2.bold())
                        .foregroundStyle(.purple)
                }
            }
            if let error = estimator.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Describe your meal")
        } footer: {
            if !KeychainService.hasAPIKey {
                Text("Add your Claude API key in Settings to use estimates.")
            }
        }
    }

    private func chipRow(_ items: [FoodItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items) { item in
                    Button { quickLog(item) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text("\(Int(item.calories)) kcal · \(Int(item.proteinG))g P")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { vm.fill(from: item) } label: { Label("Edit before logging", systemImage: "pencil") }
                        Button { repo.toggleFavorite(item) } label: {
                            Label(item.isFavorite ? "Remove from favorites" : "Add to favorites",
                                  systemImage: item.isFavorite ? "star.slash" : "star")
                        }
                        Button(role: .destructive) { repo.deleteSavedFood(item) } label: {
                            Label("Remove from list", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
    }

    private func numberField(_ label: String, text: Binding<String>, unit: String, field: Field,
                             placeholder: String = "0") -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focus, equals: field)
                .frame(maxWidth: 160)
            Text(unit).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
        }
    }

    // MARK: Actions

    private func quickLog(_ item: FoodItem) {
        lastEntry = repo.quickLog(item, meal: vm.meal, date: date)
        vm.lastLoggedName = item.name
        logCount += 1
    }

    private func logManual() {
        guard vm.canLog else { return }
        lastEntry = repo.log(name: vm.name, macros: vm.macros, meal: vm.meal, date: date,
                             saveAsFavorite: vm.saveAsFavorite, source: vm.source)
        vm.lastLoggedName = lastEntry?.name
        vm.reset()
        estimator.clear()
        focus = nil
        logCount += 1
    }

    private func undo() {
        if let lastEntry { repo.delete(lastEntry) }
        lastEntry = nil
        vm.lastLoggedName = nil
    }

    private func advanceFocus() {
        switch focus {
        case .name: focus = .calories
        case .calories: focus = .protein
        case .protein: focus = .carbs
        case .carbs: focus = .fat
        default: focus = nil
        }
    }
}

#Preview {
    AddFoodView(initialMeal: .lunch, date: .now)
        .modelContainer(PreviewData.container)
}
