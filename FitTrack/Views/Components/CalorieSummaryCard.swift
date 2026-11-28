import SwiftUI

/// Big calorie ring with remaining calories, plus macro rings underneath.
struct CalorieSummaryCard: View {
    var eaten: MacroTotals
    var targets: MacroTotals
    /// Extra calories added from exercise (Phase 2). Zero for now.
    var bonusCalories: Double = 0

    private var budget: Double { targets.calories + bonusCalories }
    private var remaining: Double { budget - eaten.calories }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 24) {
                ZStack {
                    RingView(progress: budget > 0 ? eaten.calories / budget : 0,
                             color: MacroKind.calories.color, lineWidth: 16)
                    VStack(spacing: 2) {
                        Text("\(Int(abs(remaining).rounded()))")
                            .font(.title.bold())
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(remaining >= 0 ? "kcal left" : "kcal over")
                            .font(.caption)
                            .foregroundStyle(remaining >= 0 ? Color.secondary : Color.red)
                    }
                }
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 10) {
                    statRow("Target", targets.calories)
                    if bonusCalories > 0 { statRow("Exercise", bonusCalories, prefix: "+") }
                    statRow("Eaten", eaten.calories)
                }
                Spacer(minLength: 0)
            }

            HStack {
                ForEach([MacroKind.protein, .carbs, .fat], id: \.self) { kind in
                    MacroRing(kind: kind, eaten: kind.value(in: eaten), target: kind.value(in: targets))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }

    private func statRow(_ label: String, _ value: Double, prefix: String = "") -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text("\(prefix)\(Int(value.rounded())) kcal").font(.headline).monospacedDigit()
        }
    }
}

#Preview {
    CalorieSummaryCard(eaten: MacroTotals(calories: 1450, protein: 110, carbs: 150, fat: 45),
                       targets: MacroTotals(calories: 2100, protein: 165, carbs: 210, fat: 65),
                       bonusCalories: 220)
        .padding()
}
