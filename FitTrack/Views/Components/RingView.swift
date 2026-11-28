import SwiftUI

/// Circular progress ring. Shows a second lap in a darker shade when over 100%.
struct RingView: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .brightness(-0.3)
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.easeOut(duration: 0.5), value: progress)
    }
}

/// Small labelled ring used in a row of macros.
struct MacroRing: View {
    var kind: MacroKind
    var eaten: Double
    var target: Double

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RingView(progress: target > 0 ? eaten / target : 0, color: kind.color, lineWidth: 8)
                VStack(spacing: 0) {
                    Text("\(Int(eaten.rounded()))")
                        .font(.subheadline.bold())
                        .monospacedDigit()
                    Text("/\(Int(target.rounded()))\(kind.unit == "g" ? "g" : "")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 70, height: 70)
            Text(kind.label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.label): \(Int(eaten)) of \(Int(target)) \(kind.unit)")
    }
}

#Preview {
    HStack {
        MacroRing(kind: .protein, eaten: 120, target: 160)
        MacroRing(kind: .carbs, eaten: 230, target: 200)
        MacroRing(kind: .fat, eaten: 40, target: 70)
    }
    .padding()
}
