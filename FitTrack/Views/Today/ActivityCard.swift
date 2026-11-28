import SwiftUI

/// Steps, active energy and workouts read from Apple Health.
struct ActivityCard: View {
    let steps: Double
    let activeKcal: Double
    let bonus: Double
    let workouts: [WorkoutSummary]
    let manualWorkoutDone: Bool
    let isTrainingDay: Bool
    let onToggleManualWorkout: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Activity").font(.headline)
                Spacer()
                Image(systemName: "heart.fill").foregroundStyle(.red).font(.caption)
                Text("Apple Health").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                stat(value: Int(steps).formatted(), label: "steps", symbol: "figure.walk", color: .green)
                stat(value: "\(Int(activeKcal))", label: "active kcal", symbol: "flame.fill", color: .orange)
                stat(value: "+\(Int(bonus))", label: "added to budget", symbol: "plus.forwardslash.minus", color: .blue)
            }

            if workouts.isEmpty {
                HStack {
                    Text(isTrainingDay ? "No workout from Apple Health yet." : "Rest day. No workout needed.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(manualWorkoutDone ? "Undo" : "Mark done", action: onToggleManualWorkout)
                        .font(.subheadline.bold())
                        .buttonStyle(.bordered)
                }
            } else {
                ForEach(workouts) { w in
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(w.name)
                        Spacer()
                        Text("\(Int(w.minutes)) min · \(Int(w.activeKcal)) kcal")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }

    private func stat(value: String, label: String, symbol: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
