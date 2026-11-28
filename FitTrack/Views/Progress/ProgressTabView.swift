import SwiftUI
import SwiftData
import Charts

/// Progress tab: weight chart (7-day moving average vs goal line) and weekly summary.
struct ProgressTabView: View {
    let profile: UserProfile
    var health: HealthDataProviding = HealthKitService.shared

    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date) private var entries: [WeightEntry]
    @State private var vm = ProgressViewModel()
    @State private var showingLogWeight = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WeightChartCard(vm: vm, entries: entries, profile: profile)
                    if let summary = vm.summary {
                        WeeklySummaryCard(summary: summary, profile: profile)
                    }
                    RecentWeightsCard(entries: Array(entries.suffix(10).reversed()), units: profile.unitSystem) { entry in
                        WeightRepository(context: context).delete(entry, profile: profile)
                        vm.rebuildSummary(context: context, profile: profile)
                    }
                }
                .padding()
            }
            .background(Color.screenBackground)
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingLogWeight = true } label: {
                        Label("Log weight", systemImage: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showingLogWeight) {
                LogWeightSheet(units: profile.unitSystem, lastKg: entries.last?.kg ?? profile.currentWeightKg) { kg, date in
                    WeightRepository(context: context).log(kg: kg, date: date, profile: profile)
                    vm.rebuildSummary(context: context, profile: profile)
                }
                .presentationDetents([.medium])
            }
            .refreshable { await vm.refresh(context: context, profile: profile, health: health) }
            .task { await vm.refresh(context: context, profile: profile, health: health) }
        }
    }
}

// MARK: - Weight chart

private struct WeightChartCard: View {
    @Bindable var vm: ProgressViewModel
    let entries: [WeightEntry]
    let profile: UserProfile
    @State private var selectedDate: Date?

    private let averageColor = Color.blue
    private let goalColor = Color.gray

    var body: some View {
        let data = vm.series(from: entries, profile: profile)
        let units = profile.unitSystem

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weight").font(.headline)
                    if let latest = data.average.last {
                        Text("7-day avg \(latest.kg.formatted(.number.precision(.fractionLength(1)))) \(units.weightUnit)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Picker("Range", selection: $vm.range) {
                    ForEach(ProgressViewModel.Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)
            }

            if data.raw.count < 2 {
                ContentUnavailableView("Not enough data yet", systemImage: "scalemass",
                                       description: Text("Log your weight (or let Apple Health sync it) for a few days to see your trend."))
                    .frame(height: 220)
            } else {
                Chart {
                    ForEach(data.raw) { p in
                        PointMark(x: .value("Date", p.date, unit: .day), y: .value("Weight", p.kg))
                            .foregroundStyle(averageColor.opacity(0.3))
                            .symbolSize(30)
                    }
                    ForEach(data.average) { p in
                        LineMark(x: .value("Date", p.date, unit: .day), y: .value("Weight", p.kg),
                                 series: .value("Series", "7-day average"))
                            .foregroundStyle(by: .value("Series", "7-day average"))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                            .interpolationMethod(.monotone)
                    }
                    ForEach(data.goal) { p in
                        LineMark(x: .value("Date", p.date, unit: .day), y: .value("Weight", p.kg),
                                 series: .value("Series", "Goal"))
                            .foregroundStyle(by: .value("Series", "Goal"))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                    if let selectedDate, let point = nearest(to: selectedDate, in: data.average) {
                        RuleMark(x: .value("Selected", point.date, unit: .day))
                            .foregroundStyle(Color.secondary.opacity(0.4))
                            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                VStack(spacing: 2) {
                                    Text(point.date.formatted(.dateTime.month(.abbreviated).day()))
                                        .font(.caption2).foregroundStyle(.secondary)
                                    Text("\(point.kg.formatted(.number.precision(.fractionLength(1)))) \(units.weightUnit)")
                                        .font(.caption.bold())
                                }
                                .padding(6)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                            }
                    }
                }
                .chartForegroundStyleScale(["7-day average": averageColor, "Goal": goalColor])
                .chartLegend(position: .bottom, alignment: .leading)
                .chartYScale(domain: yDomain(data))
                .chartXSelection(value: $selectedDate)
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel()
                    }
                }
                .frame(height: 240)

                Text("Goal: \(Units.formatWeight(kg: profile.goalWeightKg, units: units)) by \(profile.targetDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }

    private func yDomain(_ data: (raw: [WeightPoint], average: [WeightPoint], goal: [WeightPoint])) -> ClosedRange<Double> {
        let values = (data.raw + data.average + data.goal).map(\.kg)
        guard let lo = values.min(), let hi = values.max() else { return 0...1 }
        let pad = max((hi - lo) * 0.1, 0.5)
        return (lo - pad)...(hi + pad)
    }

    private func nearest(to date: Date, in points: [WeightPoint]) -> WeightPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

// MARK: - Weekly summary

private struct WeeklySummaryCard: View {
    let summary: WeeklySummary
    let profile: UserProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Last 7 days").font(.headline)
                Spacer()
                Text("\(summary.start.formatted(.dateTime.month(.abbreviated).day())) – \(summary.end.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                tile(title: "Avg calories",
                     value: summary.averageCalories.map { "\(Int($0))" } ?? "–",
                     detail: "target \(profile.calorieTarget) · \(summary.daysLogged)/7 days logged")
                tile(title: "Goal adherence",
                     value: "\(summary.goalAdherencePercent)%",
                     detail: "\(summary.allGoalsDays)/7 days all goals done")
                tile(title: "Workouts",
                     value: "\(summary.workoutsCompleted)/\(summary.workoutsPlanned)",
                     detail: "completed / planned")
                tile(title: "Weight change",
                     value: summary.weightChangeKg.map { change(kg: $0) } ?? "–",
                     detail: "7-day average")
            }
            Text("Calorie target hit (±10%) on \(summary.calorieTargetDays) of \(summary.daysLogged) logged days.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }

    private func change(kg: Double) -> String {
        let value = Units.displayWeight(kg: kg, units: profile.unitSystem)
        return "\(value >= 0 ? "+" : "−")\(abs(value).formatted(.number.precision(.fractionLength(1)))) \(profile.unitSystem.weightUnit)"
    }

    private func tile(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.screenBackground, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Recent weights & logging

private struct RecentWeightsCard: View {
    let entries: [WeightEntry]
    let units: UnitSystem
    let onDelete: (WeightEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent weigh-ins").font(.headline)
            if entries.isEmpty {
                Text("No weigh-ins yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                HStack {
                    Image(systemName: entry.source == "healthkit" ? "heart.fill" : "pencil")
                        .font(.caption)
                        .foregroundStyle(entry.source == "healthkit" ? .red : .secondary)
                    Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                    Spacer()
                    Text(Units.formatWeight(kg: entry.kg, units: units)).monospacedDigit()
                }
                .font(.subheadline)
                .contextMenu {
                    if entry.source == "manual" {
                        Button("Delete", role: .destructive) { onDelete(entry) }
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct LogWeightSheet: View {
    let units: UnitSystem
    let lastKg: Double
    let onSave: (Double, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    TextField("Weight", text: $text)
                        .keyboardType(.decimalPad)
                        .font(.title)
                        .focused($focused)
                    Text(units.weightUnit).foregroundStyle(.secondary)
                }
                DatePicker("Date", selection: $date, in: ...Date.now)
            }
            .navigationTitle("Log weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let v = Units.parse(text) {
                            onSave(Units.kg(fromDisplay: v, units: units), date)
                            dismiss()
                        }
                    }
                    .disabled(parsedKg == nil)
                }
            }
            .onAppear {
                text = Units.editable(Units.displayWeight(kg: lastKg, units: units))
                focused = true
            }
        }
    }

    private var parsedKg: Double? {
        guard let v = Units.parse(text) else { return nil }
        let kg = Units.kg(fromDisplay: v, units: units)
        return (30...300).contains(kg) ? kg : nil
    }
}

#Preview {
    ProgressTabView(profile: PreviewData.profile, health: MockHealthData())
        .modelContainer(PreviewData.container)
}
