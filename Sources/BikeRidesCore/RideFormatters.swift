import Foundation

/// Shared formatting helpers for displaying ride metrics consistently across the UI and CSV exports.
public enum RideFormatters {
    /// Formats elapsed minutes as `H:MM` (e.g., `1:35`, `0:45`, `12:05`).
    public static func formatElapsedHHMM(_ totalMinutes: Int) -> String {
        let clamped = max(0, totalMinutes)
        let hours = clamped / 60
        let minutes = clamped % 60
        return String(format: "%d:%02d", hours, minutes)
    }

    /// Formats elapsed minutes as hours and minutes (e.g., `14h 35m`, `0h 45m`).
    public static func formatDurationHoursMinutes(_ totalMinutes: Int) -> String {
        let clamped = max(0, totalMinutes)
        let hours = clamped / 60
        let minutes = clamped % 60
        return "\(hours)h \(minutes)m"
    }

    /// Formats distance in miles (e.g., `24.5 mi`, `1,248.6 mi`).
    public static func formatDistance(_ miles: Double, includeUnit: Bool = true) -> String {
        let formatted = miles.formatted(
            .number
                .precision(.fractionLength(0...2))
                .grouping(.automatic)
        )
        return includeUnit ? "\(formatted) mi" : formatted
    }

    /// Formats elevation climbed in feet (e.g., `1,420 ft`).
    public static func formatElevation(_ feet: Double, includeUnit: Bool = true) -> String {
        let formatted = feet.formatted(
            .number
                .precision(.fractionLength(0...1))
                .grouping(.automatic)
        )
        return includeUnit ? "\(formatted) ft" : formatted
    }

    /// Formats average speed in mph (e.g., `16.4 mph`), or `—` when unavailable.
    public static func formatSpeed(_ mph: Double?, includeUnit: Bool = true) -> String {
        guard let mph else { return "—" }
        let formatted = mph.formatted(
            .number
                .precision(.fractionLength(1))
                .grouping(.automatic)
        )
        return includeUnit ? "\(formatted) mph" : formatted
    }

    /// Returns localized month name for month number `1...12` (e.g., `1` -> `"January"`).
    public static func monthName(for month: Int) -> String {
        guard (1...12).contains(month) else { return "\(month)" }
        let symbols = Calendar.current.monthSymbols
        return symbols[month - 1]
    }
}
