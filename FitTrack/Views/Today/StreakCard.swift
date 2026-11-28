import SwiftUI

struct StreakCard: View {
    let current: Int
    let best: Int
    let doneToday: Int
    let totalToday: Int

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "flame.fill")
                .font(.system(size: 34))
                .foregroundStyle(current > 0 ? .orange : .secondary)
                .symbolEffect(.bounce, value: current)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(current)-day streak").font(.headline)
                Text("Best: \(best) days").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(doneToday)/\(totalToday)").font(.title3.bold()).monospacedDigit()
                Text("goals today").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    StreakCard(current: 5, best: 12, doneToday: 3, totalToday: 5).padding()
}
