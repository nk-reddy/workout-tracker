import Foundation

public enum UnitConverter {
    public static let poundsPerKilogram: Double = 2.2046226218

    private static let weightFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private static let integerVolumeFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        return formatter
    }()

    public static func sanitize(_ value: Double) -> Double {
        guard value.isFinite, value > 0 else { return 0 }
        return value
    }

    public static func kgToLb(_ kg: Double) -> Double {
        sanitize(kg) * poundsPerKilogram
    }

    public static func lbToKg(_ lb: Double) -> Double {
        sanitize(lb) / poundsPerKilogram
    }

    public static func convert(_ value: Double, from source: WeightUnit, to target: WeightUnit) -> Double {
        let clean = sanitize(value)
        guard clean > 0 else { return 0 }
        if source == target { return clean }
        switch (source, target) {
        case (.kg, .lb):
            return kgToLb(clean)
        case (.lb, .kg):
            return lbToKg(clean)
        default:
            return clean
        }
    }

    public static func displayWeight(_ weightKg: Double, in unit: WeightUnit) -> Double {
        let clean = sanitize(weightKg)
        guard clean > 0 else { return 0 }
        switch unit {
        case .kg:
            return clean
        case .lb:
            return kgToLb(clean)
        }
    }

    public static func storageKg(_ value: Double, from unit: WeightUnit) -> Double {
        let clean = sanitize(value)
        guard clean > 0 else { return 0 }
        switch unit {
        case .kg:
            return clean
        case .lb:
            return lbToKg(clean)
        }
    }

    public static func roundToIncrement(_ value: Double, step: Double) -> Double {
        let clean = sanitize(value)
        guard clean > 0 else { return 0 }
        guard step.isFinite, step > 0 else { return clean }
        let rounded = (clean / step).rounded() * step
        return rounded > 0 ? rounded : 0
    }

    public static func formatWeight(_ weightKg: Double, unit: WeightUnit, includeUnit: Bool = true) -> String {
        let raw = displayWeight(weightKg, in: unit)
        let rounded = roundToPrecision(raw, places: 2)
        let numberString = weightFormatter.string(from: NSNumber(value: rounded)) ?? "0"
        return includeUnit ? "\(numberString) \(unit.symbol)" : numberString
    }

    public static func formatVolume(_ volumeKg: Double, unit: WeightUnit, compact: Bool = true) -> String {
        let value = displayWeight(volumeKg, in: unit)
        if compact && value >= 1000 {
            let thousands = value / 1000.0
            let formatted = String(format: "%.1f", thousands)
            let trimmed = formatted.hasSuffix(".0") ? String(formatted.dropLast(2)) : formatted
            return "\(trimmed)k \(unit.symbol)"
        }
        let rounded = value.rounded()
        let numberString = integerVolumeFormatter.string(from: NSNumber(value: rounded)) ?? "0"
        return "\(numberString) \(unit.symbol)"
    }

    public static func formatDuration(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    public static func formatCountdown(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    private static func roundToPrecision(_ value: Double, places: Int) -> Double {
        let clean = sanitize(value)
        guard clean > 0 else { return 0 }
        let factor = pow(10.0, Double(max(0, places)))
        let result = (clean * factor).rounded() / factor
        return result > 0 ? result : 0
    }
}
