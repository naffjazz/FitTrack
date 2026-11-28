import Foundation
import SwiftData

/// A body-weight measurement, logged in the app or imported from Apple Health.
@Model
final class WeightEntry {
    var date: Date = Date.now
    var kg: Double = 0
    /// "manual" or "healthkit".
    var source: String = "manual"
    /// HealthKit sample UUID, used to avoid importing the same sample twice.
    var externalID: String?

    init(date: Date, kg: Double, source: String = "manual", externalID: String? = nil) {
        self.date = date
        self.kg = kg
        self.source = source
        self.externalID = externalID
    }
}
