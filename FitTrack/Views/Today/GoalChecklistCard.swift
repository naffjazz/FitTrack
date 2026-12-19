import SwiftUI

struct GoalChecklistCard: View {
    let statuses: [GoalStatus]
    let waterGlasses: Int
    let onToggle: (GoalStatus) -> Void
    let onWater: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Daily goals").font(.headline)
                Spacer()
                NavigationLink {
                    GoalsSettingsView()
                } label: {
                    Text("Edit").font(.subheadline)
                }
            }
            if statuses.isEmpty {
                Text("No goals yet. Tap Edit to add some.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(statuses) { status in
                GoalRow(status: status, waterGlasses: waterGlasses,
                        onToggle: { onToggle(status) }, onWater: onWater)
                if status.id != statuses.last?.id { Divider() }
            }
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct GoalRow: View {
    let status: GoalStatus
    let waterGlasses: Int
    let onToggle: () -> Void
    let onWater: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: status.isMet ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(status.isMet ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: status.isMet) { _, new in new }
            .accessibilityLabel(status.isMet ? "Mark \(status.goal.title) not done" : "Mark \(status.goal.title) done")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: status.goal.kind.symbol)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(status.goal.title)
                        .strikethrough(status.isMet, color: .secondary)
                }
                if !status.detail.isEmpty {
                    Text(status.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                if status.goal.kind != .custom && status.goal.kind != .workout {
                    ProgressView(value: status.progress)
                        .tint(status.isMet ? .green : .accentColor)
                }
            }

            if status.goal.kind == .water {
                HStack(spacing: 4) {
                    Button { onWater(-1) } label: { Image(systemName: "minus.circle") }
                        .disabled(waterGlasses == 0)
                    Button { onWater(1) } label: { Image(systemName: "plus.circle.fill") }
                }
                .font(.title2)
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }
        }
    }
}
