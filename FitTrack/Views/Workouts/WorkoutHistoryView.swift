import SwiftUI
import SwiftData

struct WorkoutHistoryView: View {
    let units: UnitSystem
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutSession> { $0.completedAt != nil },
           sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    var body: some View {
        List {
            if sessions.isEmpty {
                ContentUnavailableView("No workouts yet", systemImage: "clock",
                                       description: Text("Finished workouts appear here."))
            }
            ForEach(sessions) { session in
                NavigationLink {
                    SessionDetailView(session: session, units: units)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.title).font(.headline)
                        Text("\(session.startedAt.formatted(date: .abbreviated, time: .shortened)) · \(session.completedSetCount) sets")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let repo = WorkoutRepository(context: context)
                offsets.map { sessions[$0] }.forEach(repo.delete)
            }
        }
        .navigationTitle("History")
    }
}

private struct SessionDetailView: View {
    let session: WorkoutSession
    let units: UnitSystem

    var body: some View {
        List {
            ForEach(session.exercises) { ex in
                Section(ex.name) {
                    ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, set in
                        HStack {
                            Text("Set \(i + 1)")
                            Spacer()
                            Text(set.weightKg.map { Units.formatWeight(kg: $0, units: units) } ?? "BW")
                            Text("× \(set.reps ?? 0)").monospacedDigit()
                            Image(systemName: set.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(set.done ? .green : .secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle(session.title)
    }
}
