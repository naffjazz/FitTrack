import SwiftUI

/// Review an adjusted plan from the weekly check-in before it replaces the current one.
struct PlanProposalView: View {
    let plan: WeeklyPlan
    let units: UnitSystem
    let onAccept: () -> Void
    let onDiscard: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("What changed") {
                    Text(plan.changesFromLastWeek)
                }
                Section("Summary") {
                    Text(plan.summary).font(.subheadline)
                }
                ForEach(plan.days) { day in
                    Section("\(day.weekdayName) · \(day.title)") {
                        ForEach(day.exercises) { ex in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(ex.name)
                                    Text(ex.prescription).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let w = ex.targetWeightKg {
                                    Text(Units.formatWeight(kg: w, units: units))
                                        .font(.subheadline).monospacedDigit()
                                }
                            }
                        }
                        if let c = day.conditioning {
                            Text("+ \(c.type), \(c.durationMinutes) min").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(plan.planName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard") { onDiscard(); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use this plan") { onAccept(); dismiss() }.font(.headline)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}
