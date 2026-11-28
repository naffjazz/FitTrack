import SwiftUI

/// Horizontal progress bar with label and "eaten / target".
struct MacroBar: View {
    var kind: MacroKind
    var eaten: Double
    var target: Double

    private var progress: Double { target > 0 ? eaten / target : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(kind.label).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(eaten.rounded())) / \(Int(target.rounded())) \(kind.unit)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(progress > 1.05 ? .red : .secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(kind.color.opacity(0.18))
                    Capsule().fill(kind.color)
                        .frame(width: geo.size.width * min(max(progress, 0), 1))
                }
            }
            .frame(height: 8)
            .animation(.easeOut(duration: 0.4), value: progress)
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        MacroBar(kind: .protein, eaten: 90, target: 160)
        MacroBar(kind: .carbs, eaten: 220, target: 200)
    }
    .padding()
}
