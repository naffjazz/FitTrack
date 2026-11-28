import SwiftUI
import SwiftData

struct PlanDayDetailView: View {
    let day: PlanDay
    let plan: WorkoutPlan
    let units: UnitSystem
    let onStart: (WorkoutSession) -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        List {
            Section {
                LabeledContent("Focus", value: day.focus)
                LabeledContent("Time", value: "~\(day.estimatedMinutes) min")
                if !day.warmup.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Warm-up").font(.subheadline.weight(.semibold))
                        Text(day.warmup).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }

            Section("Exercises") {
                ForEach(day.exercises) { ex in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(ex.name).font(.headline)
                            Spacer()
                            if let w = ex.targetWeightKg {
                                Text(Units.formatWeight(kg: w, units: units))
                                    .font(.subheadline.weight(.medium))
                                    .monospacedDigit()
                            }
                        }
                        Text("\(ex.prescription) · \(ex.rir) RIR")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if !ex.notes.isEmpty {
                            Text(ex.notes).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            if let c = day.conditioning {
                Section("Conditioning") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(c.type) · \(c.durationMinutes) min").font(.headline)
                        Text(c.details).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(day.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                onStart(WorkoutRepository(context: context).startSession(for: day, plan: plan))
            } label: {
                Label("Start workout", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .background(.bar)
        }
    }
}
