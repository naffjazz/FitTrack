import Foundation

/// Conversions and formatting. The app stores metric and converts for display.
enum Units {
    static let lbPerKg = 2.2046226218
    static let cmPerInch = 2.54

    static func kg(fromDisplay value: Double, units: UnitSystem) -> Double {
        units == .metric ? value : value / lbPerKg
    }

    static func displayWeight(kg: Double, units: UnitSystem) -> Double {
        units == .metric ? kg : kg * lbPerKg
    }

    static func formatWeight(kg: Double, units: UnitSystem, decimals: Int = 1) -> String {
        let value = displayWeight(kg: kg, units: units)
        return "\(value.formatted(.number.precision(.fractionLength(0...decimals)))) \(units.weightUnit)"
    }

    static func cm(feet: Int, inches: Int) -> Double {
        Double(feet * 12 + inches) * cmPerInch
    }

    static func feetInches(fromCm cm: Double) -> (feet: Int, inches: Int) {
        let totalInches = Int((cm / cmPerInch).rounded())
        return (totalInches / 12, totalInches % 12)
    }

    static func formatHeight(cm: Double, units: UnitSystem) -> String {
        if units == .metric { return "\(Int(cm.rounded())) cm" }
        let fi = feetInches(fromCm: cm)
        return "\(fi.feet)′ \(fi.inches)″"
    }

    /// Parses user-entered numbers, accepting "," or "." as the decimal separator.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    /// Formats a number for an editable text field (no trailing ".0").
    static func editable(_ value: Double, decimals: Int = 1) -> String {
        let factor = pow(10, Double(decimals))
        let rounded = (value * factor).rounded() / factor
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(rounded)
    }
}
