import Foundation
import SwiftData

@MainActor
struct WeightRepository {
    let context: ModelContext

    func all() -> [WeightEntry] {
        (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
    }

    func log(kg: Double, date: Date, profile: UserProfile) {
        context.insert(WeightEntry(date: date, kg: kg))
        updateProfileWeight(profile)
        save()
    }

    func delete(_ entry: WeightEntry, profile: UserProfile) {
        context.delete(entry)
        updateProfileWeight(profile)
        save()
    }

    /// Imports Apple Health body-mass samples from the last 180 days that aren't stored yet.
    @discardableResult
    func importFromHealth(_ health: HealthDataProviding, profile: UserProfile) async -> Int {
        guard health.isAvailable,
              let since = Calendar.current.date(byAdding: .day, value: -180, to: .now),
              let samples = try? await health.bodyMass(since: since) else { return 0 }
        let known = Set(all().compactMap(\.externalID))
        var added = 0
        for sample in samples where !known.contains(sample.id.uuidString) {
            context.insert(WeightEntry(date: sample.date, kg: sample.kg, source: "healthkit",
                                       externalID: sample.id.uuidString))
            added += 1
        }
        if added > 0 {
            updateProfileWeight(profile)
            save()
        }
        return added
    }

    /// Keeps the profile's current weight (and so the calorie targets) in step with the latest reading.
    private func updateProfileWeight(_ profile: UserProfile) {
        guard let latest = all().last else { return }
        if abs(latest.kg - profile.currentWeightKg) > 0.05 {
            profile.currentWeightKg = latest.kg
            profile.recalculateTargets()
        }
    }

    private func save() {
        do { try context.save() } catch { print("WeightRepository save failed: \(error)") }
    }
}

/// Plain-language weight trend for Claude's weekly adjustment.
@MainActor
enum WeightTrend {
    static func summary(context: ModelContext) -> String? {
        let entries = WeightRepository(context: context).all()
        let daily = WeightAnalytics.dailyAverages(entries.map { (date: $0.date, kg: $0.kg) })
        let average = WeightAnalytics.movingAverage(daily)
        guard let latest = average.last else { return nil }
        var text = "7-day average \(String(format: "%.1f", latest.kg)) kg"
        if let rate = WeightAnalytics.weeklyRate(average) {
            text += ", changing \(String(format: "%+.2f", rate)) kg/week over the last 2 weeks"
        } else {
            text += " (not enough data for a trend yet)"
        }
        return text
    }
}
