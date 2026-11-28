import SwiftUI
import SwiftData

/// In-gym logging: check off sets, enter weight and reps, rest timer between sets.
struct WorkoutSessionView: View {
    let units: UnitSystem
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var vm: WorkoutSessionViewModel?
    @State private var confirmingFinish = false
    @State private var confirmingDiscard = false
    private let session: WorkoutSession

    init(session: WorkoutSession, units: UnitSystem) {
        self.session = session
        self.units = units
    }

    var body: some View {
        NavigationStack {
            Group {
                if let vm {
                    content(vm)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Menu {
                        Button("Close (keep progress)") { dismiss() }
                        Button("Discard workout", role: .destructive) { confirmingDiscard = true }
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") { confirmingFinish = true }
                        .font(.headline)
                }
            }
            .confirmationDialog("Finish workout?", isPresented: $confirmingFinish, titleVisibility: .visible) {
                Button("Finish and save") {
                    vm?.finish()
                    dismiss()
                }
            } message: {
                if let vm { Text("\(vm.completedSets) of \(vm.totalSets) sets done.") }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) {
                    vm?.discard()
                    dismiss()
                }
            }
        }
        .onAppear {
            if vm == nil { vm = WorkoutSessionViewModel(session: session, context: context) }
        }
    }

    private func content(_ vm: WorkoutSessionViewModel) -> some View {
        List {
            Section {
                ProgressView(value: vm.progress) {
                    Text("\(vm.completedSets) / \(vm.totalSets) sets")
                        .font(.subheadline)
                        .monospacedDigit()
                }
            }
            ForEach(vm.exercises.indices, id: \.self) { e in
                ExerciseSection(vm: vm, exerciseIndex: e, units: units)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if vm.restEndsAt != nil {
                RestTimerBar(vm: vm)
            }
        }
    }
}

private struct ExerciseSection: View {
    @Bindable var vm: WorkoutSessionViewModel
    let exerciseIndex: Int
    let units: UnitSystem

    private var exercise: ExerciseLog { vm.exercises[exerciseIndex] }

    var body: some View {
        Section {
            HStack {
                Text("Set").frame(width: 34, alignment: .leading)
                Text(units.weightUnit).frame(maxWidth: .infinity)
                Text("Reps").frame(maxWidth: .infinity)
                Spacer().frame(width: 36)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            ForEach(exercise.sets.indices, id: \.self) { s in
                SetRow(vm: vm, exerciseIndex: exerciseIndex, setIndex: s, units: units)
            }
            .onDelete { offsets in
                offsets.sorted(by: >).forEach { vm.removeSet(exercise: exerciseIndex, set: $0) }
            }

            Button {
                vm.addSet(exercise: exerciseIndex)
            } label: {
                Label("Add set", systemImage: "plus").font(.subheadline)
            }
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name).font(.headline).foregroundStyle(.primary).textCase(nil)
                Text("Target \(exercise.targetSets) × \(exercise.repsLow == exercise.repsHigh ? "\(exercise.repsLow)" : "\(exercise.repsLow)–\(exercise.repsHigh)") · rest \(PlanExercise.formatRest(exercise.restSeconds))")
                    .textCase(nil)
                if let last = vm.lastPerformance(for: exercise) {
                    Text("Last time: \(last)").textCase(nil)
                }
            }
        } footer: {
            if !exercise.notes.isEmpty { Text(exercise.notes) }
        }
    }
}

private struct SetRow: View {
    @Bindable var vm: WorkoutSessionViewModel
    let exerciseIndex: Int
    let setIndex: Int
    let units: UnitSystem

    @State private var weightText = ""
    @State private var repsText = ""

    private var set: SetLog { vm.exercises[exerciseIndex].sets[setIndex] }

    var body: some View {
        HStack {
            Text("\(setIndex + 1)")
                .font(.subheadline.bold())
                .frame(width: 34, alignment: .leading)
            TextField("–", text: $weightText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .onChange(of: weightText) { _, text in
                    let kg = Units.parse(text).map { Units.kg(fromDisplay: $0, units: units) }
                    vm.setWeight(kg, exercise: exerciseIndex, set: setIndex)
                }
            TextField("\(vm.exercises[exerciseIndex].repsHigh)", text: $repsText)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .onChange(of: repsText) { _, text in
                    vm.setReps(Int(text), exercise: exerciseIndex, set: setIndex)
                }
            Button {
                vm.toggleSet(exercise: exerciseIndex, set: setIndex)
                syncFromModel()
            } label: {
                Image(systemName: set.done ? "checkmark.square.fill" : "square")
                    .font(.title2)
                    .foregroundStyle(set.done ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .frame(width: 36)
            .sensoryFeedback(.impact(weight: .medium), trigger: set.done)
        }
        .opacity(set.done ? 0.7 : 1)
        .onAppear(perform: syncFromModel)
        .onChange(of: set.weightKg) { _, _ in
            // Reflect weights carried forward from earlier sets.
            if Units.parse(weightText) == nil { syncFromModel() }
        }
    }

    private func syncFromModel() {
        let s = set
        weightText = s.weightKg.map { Units.editable(Units.displayWeight(kg: $0, units: units)) } ?? ""
        repsText = s.reps.map(String.init) ?? ""
    }
}

struct RestTimerBar: View {
    @Bindable var vm: WorkoutSessionViewModel
    @State private var didFinish = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = max(0, (vm.restEndsAt ?? context.date).timeIntervalSince(context.date))
            HStack(spacing: 16) {
                ZStack {
                    RingView(progress: vm.restDuration > 0 ? remaining / Double(vm.restDuration) : 0,
                             color: .blue, lineWidth: 5)
                    Image(systemName: "timer").font(.caption)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading) {
                    Text("Rest").font(.caption).foregroundStyle(.secondary)
                    Text(format(remaining)).font(.title2.bold()).monospacedDigit()
                }
                Spacer()
                Button("+15s") { vm.addRest(15) }.buttonStyle(.bordered)
                Button("Skip") { vm.cancelRest() }.buttonStyle(.borderedProminent)
            }
            .padding()
            .background(.regularMaterial)
            .onChange(of: remaining <= 0) { _, done in
                if done {
                    didFinish.toggle()
                    vm.cancelRest()
                }
            }
        }
        .sensoryFeedback(.warning, trigger: didFinish)
    }

    private func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }
}
