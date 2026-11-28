import SwiftUI
import SwiftData

/// Customize the daily checklist: enable/disable, reorder, edit targets, add custom goals.
struct GoalsSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GoalDefinition.sortOrder) private var goals: [GoalDefinition]
    @State private var newGoalTitle = ""

    var body: some View {
        List {
            Section {
                ForEach(goals) { goal in
                    GoalEditRow(goal: goal)
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
            } header: {
                Text("Checklist")
            } footer: {
                Text("Protein, steps, water, workout and meals are checked automatically. You can tick any goal by hand on the Today tab.")
            }

            Section("Add a custom goal") {
                HStack {
                    TextField("e.g. Stretch 10 minutes", text: $newGoalTitle)
                        .onSubmit(addCustom)
                    Button("Add", action: addCustom)
                        .disabled(newGoalTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            let existingKinds = Set(goals.map(\.kind))
            let missing = GoalKind.allCases.filter { $0 != .custom && !existingKinds.contains($0) }
            if !missing.isEmpty {
                Section("Add a built-in goal") {
                    ForEach(missing) { kind in
                        Button {
                            add(GoalDefinition(kind: kind, target: kind == .steps ? 8000 : kind == .water ? 8 : 0))
                        } label: {
                            Label(kind.defaultTitle, systemImage: kind.symbol)
                        }
                    }
                }
            }
        }
        .navigationTitle("Daily goals")
        .toolbar { EditButton() }
    }

    private func addCustom() {
        let title = newGoalTitle.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        add(GoalDefinition(kind: .custom, title: title))
        newGoalTitle = ""
    }

    private func add(_ goal: GoalDefinition) {
        goal.sortOrder = (goals.map(\.sortOrder).max() ?? -1) + 1
        context.insert(goal)
        try? context.save()
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = goals
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, goal) in reordered.enumerated() { goal.sortOrder = index }
        try? context.save()
    }

    private func delete(_ offsets: IndexSet) {
        offsets.map { goals[$0] }.forEach { context.delete($0) }
        try? context.save()
    }
}

private struct GoalEditRow: View {
    @Bindable var goal: GoalDefinition
    @State private var targetText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $goal.isEnabled) {
                HStack {
                    Image(systemName: goal.kind.symbol).foregroundStyle(.secondary).frame(width: 22)
                    TextField("Title", text: $goal.title)
                }
            }
            if let unit = goal.kind.targetUnit {
                HStack {
                    Text("Target").font(.caption).foregroundStyle(.secondary)
                    TextField("0", text: $targetText)
                        .keyboardType(.numberPad)
                        .font(.caption)
                        .frame(maxWidth: 80)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: targetText) { _, text in
                            if let v = Units.parse(text) { goal.target = max(0, v) }
                        }
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.leading, 30)
            }
        }
        .onAppear { targetText = Units.editable(goal.target, decimals: 0) }
    }
}

#Preview {
    NavigationStack { GoalsSettingsView() }
        .modelContainer(PreviewData.container)
}
