import Foundation

/// A timezone-independent calendar date (YYYY-MM-DD) for recording bicycle rides.
public struct RideDate: Hashable, Codable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        guard let date = calendar.date(from: components) else {
            return nil
        }
        let validated = calendar.dateComponents([.year, .month, .day], from: date)
        guard validated.year == year, validated.month == month, validated.day == day else {
            return nil
        }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Creates a `RideDate` from a `Foundation.Date` using the given calendar (defaults to current).
    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 2000
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    /// Today's local calendar date.
    public static var today: RideDate {
        RideDate(date: Date())
    }

    /// Canonical ISO-8601 date string (`YYYY-MM-DD`).
    public var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var description: String {
        isoString
    }

    /// Converts to a `Foundation.Date` at local noon to avoid DST / midnight shifts in `DatePicker`.
    public func toDate(calendar: Calendar = .current) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        components.minute = 0
        components.second = 0
        return calendar.date(from: components) ?? Date()
    }

    /// Parses common date string formats (`YYYY-MM-DD`, `YYYY/MM/DD`, `M/D/YYYY`, `MM/DD/YYYY`, or ISO-8601 timestamps).
    public static func parse(_ raw: String) -> RideDate? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Handle ISO date or ISO timestamp prefix: YYYY-MM-DD or YYYY-MM-DDTHH:MM:SS...
        let datePortion: String
        if let tIndex = trimmed.firstIndex(where: { $0 == "T" || $0 == " " }) {
            let prefix = String(trimmed[..<tIndex])
            if prefix.contains("-") || prefix.contains("/") {
                datePortion = prefix
            } else {
                datePortion = trimmed
            }
        } else {
            datePortion = trimmed
        }

        // 1. YYYY-MM-DD or YYYY/MM/DD
        for separator in ["-", "/"] as [Character] {
            let parts = datePortion.split(separator: separator).map(String.init)
            if parts.count == 3 {
                if parts[0].count == 4,
                   let y = Int(parts[0]),
                   let m = Int(parts[1]),
                   let d = Int(parts[2]),
                   let parsed = RideDate(year: y, month: m, day: d) {
                    return parsed
                }
                // 2. M/D/YYYY or MM/DD/YYYY or M-D-YYYY
                if parts[2].count == 4,
                   let m = Int(parts[0]),
                   let d = Int(parts[1]),
                   let y = Int(parts[2]),
                   let parsed = RideDate(year: y, month: m, day: d) {
                    return parsed
                }
                // 3. M/D/YY (assume 2000-2099)
                if parts[2].count == 2,
                   let m = Int(parts[0]),
                   let d = Int(parts[1]),
                   let shortY = Int(parts[2]),
                   let parsed = RideDate(year: 2000 + shortY, month: m, day: d) {
                    return parsed
                }
            }
        }

        // 4. Fallback: medium/abbreviated English date strings like "Nov 30, 2026"
        let fallbackFormats = ["MMM d, yyyy", "MMMM d, yyyy", "d MMM yyyy"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in fallbackFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                var utcCalendar = Calendar(identifier: .gregorian)
                utcCalendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
                return RideDate(date: date, calendar: utcCalendar)
            }
        }

        return nil
    }

    public static func < (lhs: RideDate, rhs: RideDate) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let str = try container.decode(String.self)
        guard let parsed = RideDate.parse(str) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid RideDate string: \(str)"
            )
        }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }
}
