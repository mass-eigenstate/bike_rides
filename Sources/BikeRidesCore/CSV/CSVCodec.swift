import Foundation

/// A single row-level issue encountered while parsing a CSV file.
public struct CSVRowIssue: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let lineNumber: Int
    public let reason: String

    public init(id: UUID = UUID(), lineNumber: Int, reason: String) {
        self.id = id
        self.lineNumber = lineNumber
        self.reason = reason
    }
}

/// Result of parsing a CSV file into rides, along with any row warnings.
public struct CSVImportResult: Equatable, Sendable {
    public let rides: [Ride]
    public let issues: [CSVRowIssue]

    public init(rides: [Ride], issues: [CSVRowIssue]) {
        self.rides = rides
        self.issues = issues
    }
}

/// Errors that prevent a CSV file from being parsed at all.
public enum CSVCodecError: Error, LocalizedError, Equatable, Sendable {
    case emptyFile
    case missingRequiredColumns([String])

    public var errorDescription: String? {
        switch self {
        case .emptyFile:
            return "The selected CSV file is empty."
        case .missingRequiredColumns(let missing):
            return "CSV header is missing required column(s): \(missing.joined(separator: ", "))."
        }
    }
}

/// RFC 4180 CSV encoder and flexible-header decoder for bicycle rides.
public enum CSVCodec {
    public static let exportHeaders: [String] = [
        "Date",
        "Rider",
        "Ride Type",
        "Starting Location",
        "Bike",
        "Distance (mi)",
        "Elevation (ft)",
        "Elapsed Time (HH:MM)",
        "Average Speed (mph)",
        "Strava URL",
    ]

    // MARK: - Export

    /// Encodes rides into an RFC 4180 CSV string with a header row.
    public static func encode(_ rides: [Ride]) -> String {
        var lines: [String] = []
        lines.reserveCapacity(rides.count + 1)
        lines.append(exportHeaders.map(escapeField).joined(separator: ","))

        for ride in rides {
            let distanceStr = formatDecimalForCSV(ride.distanceMiles, maxFractionDigits: 2)
            let elevationStr = formatDecimalForCSV(ride.elevationFeet, maxFractionDigits: 1)
            let elapsedStr = RideFormatters.formatElapsedHHMM(ride.elapsedMinutes)
            let speedStr: String
            if let speed = ride.averageSpeedMph, speed.isFinite {
                speedStr = String(format: "%.2f", speed)
            } else {
                speedStr = ""
            }

            let fields: [String] = [
                ride.date.isoString,
                ride.rider,
                ride.environment.rawValue,
                ride.startLocation,
                ride.bike,
                distanceStr,
                elevationStr,
                elapsedStr,
                speedStr,
                ride.stravaURL,
            ]
            lines.append(fields.map(escapeField).joined(separator: ","))
        }

        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Import

    /// Decodes an RFC 4180 CSV string into rides using flexible header matching.
    public static func decode(_ csvString: String) throws -> CSVImportResult {
        var content = csvString
        // Strip UTF-8 BOM if present
        if content.hasPrefix("\u{FEFF}") {
            content.removeFirst()
        }

        let rows = parseRFC4180Rows(content)
        guard let headerRow = rows.first, !headerRow.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw CSVCodecError.emptyFile
        }

        let mapping = ColumnMapping(headers: headerRow)
        var missingRequired: [String] = []
        if mapping.date == nil { missingRequired.append("Date") }
        if mapping.distance == nil { missingRequired.append("Distance") }
        if !missingRequired.isEmpty {
            throw CSVCodecError.missingRequiredColumns(missingRequired)
        }

        var rides: [Ride] = []
        var issues: [CSVRowIssue] = []

        for (offset, row) in rows.dropFirst().enumerated() {
            let lineNumber = offset + 2 // 1-indexed including header row
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                continue
            }

            let rawDate = fieldValue(row, at: mapping.date)
            guard let parsedDate = RideDate.parse(rawDate) else {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Invalid or missing date: '\(rawDate)'"))
                continue
            }

            let rawDistance = fieldValue(row, at: mapping.distance)
            guard let distanceMiles = parseNumber(rawDistance), distanceMiles >= 0 else {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Invalid distance: '\(rawDistance)'"))
                continue
            }

            let rawElevation = fieldValue(row, at: mapping.elevation)
            let elevationFeet: Double
            if rawElevation.isEmpty {
                elevationFeet = 0
            } else if let parsedElevation = parseNumber(rawElevation), parsedElevation >= 0 {
                elevationFeet = parsedElevation
            } else {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Invalid elevation: '\(rawElevation)'"))
                continue
            }

            let rawElapsed = fieldValue(row, at: mapping.elapsed)
            let elapsedMinutes: Int
            if rawElapsed.isEmpty {
                elapsedMinutes = 0
            } else if let parsedMinutes = parseElapsedMinutes(rawElapsed), parsedMinutes >= 0 {
                elapsedMinutes = parsedMinutes
            } else {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Invalid elapsed time: '\(rawElapsed)'"))
                continue
            }

            let rawEnvironment = fieldValue(row, at: mapping.environment)
            let environment: RideEnvironment
            if rawEnvironment.isEmpty {
                environment = .outdoor
            } else if let parsedEnv = RideEnvironment.parse(rawEnvironment, columnIsIndoorFlag: mapping.environmentIsIndoorFlag) {
                environment = parsedEnv
            } else {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Unrecognized ride type '\(rawEnvironment)'; defaulted to Outdoor"))
                environment = .outdoor
            }

            let rider = fieldValue(row, at: mapping.rider)
            let startLocation = fieldValue(row, at: mapping.startLocation)
            let bike = fieldValue(row, at: mapping.bike)
            let stravaURL = fieldValue(row, at: mapping.stravaURL)

            if !Ride.isValidOptionalStravaURL(stravaURL) {
                issues.append(CSVRowIssue(lineNumber: lineNumber, reason: "Invalid Strava URL '\(stravaURL)'; imported as blank"))
            }
            let safeURL = Ride.isValidOptionalStravaURL(stravaURL) ? stravaURL : ""

            rides.append(
                Ride(
                    date: parsedDate,
                    rider: rider.isEmpty ? "Unknown" : rider,
                    environment: environment,
                    startLocation: startLocation,
                    bike: bike.isEmpty ? "Unknown" : bike,
                    distanceMiles: distanceMiles,
                    elevationFeet: elevationFeet,
                    elapsedMinutes: elapsedMinutes,
                    stravaURL: safeURL
                )
            )
        }

        return CSVImportResult(rides: rides, issues: issues)
    }

    /// Separates incoming rides into unique rides and a count of duplicates against `existing` (and earlier entries in `incoming`).
    public static func partitionDuplicates(
        incoming: [Ride],
        existing: [Ride]
    ) -> (unique: [Ride], duplicateCount: Int) {
        var seen = Set(existing.map(\.duplicateKey))
        var unique: [Ride] = []
        var duplicateCount = 0
        for ride in incoming {
            if seen.insert(ride.duplicateKey).inserted {
                unique.append(ride)
            } else {
                duplicateCount += 1
            }
        }
        return (unique, duplicateCount)
    }

    // MARK: - Duration & Number Parsers

    /// Parses elapsed time strings into integer minutes.
    /// Supports `H:MM`, `HH:MM`, `H:MM:SS` (rounded to nearest minute), `Xh Ym`, `Xh`, `Ym`, or plain numeric minutes.
    public static func parseElapsedMinutes(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }

        // Colon-separated: H:MM or H:MM:SS
        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":").map(String.init)
            if parts.count == 2,
               let hours = Int(parts[0].trimmingCharacters(in: .whitespaces)),
               let minutes = Int(parts[1].trimmingCharacters(in: .whitespaces)),
               hours >= 0, minutes >= 0 {
                return overflowSafeMinutes(hours: hours, minutes: minutes)
            }
            if parts.count == 3,
               let hours = Int(parts[0].trimmingCharacters(in: .whitespaces)),
               let minutes = Int(parts[1].trimmingCharacters(in: .whitespaces)),
               let seconds = Int(parts[2].trimmingCharacters(in: .whitespaces)),
               hours >= 0, minutes >= 0, seconds >= 0 {
                let (hSec, hOverflow) = hours.multipliedReportingOverflow(by: 3600)
                let (mSec, mOverflow) = minutes.multipliedReportingOverflow(by: 60)
                let (hmSec, hmOverflow) = hSec.addingReportingOverflow(mSec)
                let (totalSeconds, sOverflow) = hmSec.addingReportingOverflow(seconds)
                guard !hOverflow, !mOverflow, !hmOverflow, !sOverflow else {
                    return nil
                }
                return Int(exactly: (Double(totalSeconds) / 60.0).rounded())
            }
            return nil
        }

        // Human-readable "1h 35m", "2h", "45m", "1hr 20min"
        let hrMinPattern = #"^(?:(\d+)\s*(?:h|hr|hrs|hour|hours))?\s*(?:(\d+)\s*(?:m|min|mins|minute|minutes))?$"#
        if let regex = try? NSRegularExpression(pattern: hrMinPattern, options: []),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) {
            let hoursRange = Range(match.range(at: 1), in: trimmed)
            let minsRange = Range(match.range(at: 2), in: trimmed)
            if hoursRange != nil || minsRange != nil {
                let hours: Int
                if let hoursRange {
                    guard let parsedHours = Int(trimmed[hoursRange]) else { return nil }
                    hours = parsedHours
                } else {
                    hours = 0
                }
                let mins: Int
                if let minsRange {
                    guard let parsedMins = Int(trimmed[minsRange]) else { return nil }
                    mins = parsedMins
                } else {
                    mins = 0
                }
                return overflowSafeMinutes(hours: hours, minutes: mins)
            }
        }

        // Plain numeric minutes (e.g. "95" or "95.5")
        if let numeric = parseNumber(trimmed), numeric >= 0,
           let minutes = Int(exactly: numeric.rounded()) {
            return minutes
        }

        return nil
    }

    private static func overflowSafeMinutes(hours: Int, minutes: Int) -> Int? {
        let (hourMinutes, mulOverflow) = hours.multipliedReportingOverflow(by: 60)
        let (total, addOverflow) = hourMinutes.addingReportingOverflow(minutes)
        guard !mulOverflow, !addOverflow else { return nil }
        return total
    }

    // MARK: - Private Helpers

    private struct ColumnMapping {
        var date: Int?
        var rider: Int?
        var environment: Int?
        var environmentIsIndoorFlag: Bool = false
        var startLocation: Int?
        var bike: Int?
        var distance: Int?
        var elevation: Int?
        var elapsed: Int?
        var stravaURL: Int?

        init(headers: [String]) {
            for (index, rawHeader) in headers.enumerated() {
                let key = normalizeHeader(rawHeader)
                switch key {
                case "date", "ridedate", "activitydate":
                    if date == nil { date = index }
                case "rider", "person", "cyclist", "ridername", "name":
                    if rider == nil { rider = index }
                case "ridetype", "type", "environment", "indooroutdoor", "outdoorindoor", "outdoor":
                    if environment == nil {
                        environment = index
                        environmentIsIndoorFlag = false
                    }
                case "indoor", "isindoor":
                    if environment == nil {
                        environment = index
                        environmentIsIndoorFlag = true
                    }
                case "startinglocation", "startlocation", "location", "start", "startplace":
                    if startLocation == nil { startLocation = index }
                case "bike", "bikeridden", "bicycle", "gear", "bikename":
                    if bike == nil { bike = index }
                case "distancemi", "distancemiles", "totaldistance", "totaldistancemi", "totaldistancemiles", "distance", "miles":
                    if distance == nil { distance = index }
                case "elevationft", "elevationfeet", "elevationgain", "elevationgainft", "elevationgainfeet",
                     "climbed", "climbedft", "climbedfeet", "totalclimbed", "totalclimbedft", "totalclimbedfeet",
                     "distanceclimbed", "distanceclimbedft", "distanceclimbedfeet", "elevation", "climb":
                    if elevation == nil { elevation = index }
                case "elapsedtimehhmm", "elapsedtime", "elapsed", "duration", "time", "elapsedminutes", "movingtime", "minutes":
                    if elapsed == nil { elapsed = index }
                case "stravaurl", "strava", "stravalink", "url", "link", "rideurl":
                    if stravaURL == nil { stravaURL = index }
                default:
                    break
                }
            }
        }

        private func normalizeHeader(_ header: String) -> String {
            header.lowercased().filter { $0.isLetter || $0.isNumber }
        }
    }

    private static func fieldValue(_ row: [String], at index: Int?) -> String {
        guard let index, index < row.count else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseNumber(_ raw: String) -> Double? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        cleaned = cleaned.replacingOccurrences(of: ",", with: "")
        for suffix in ["miles", "mile", "mi", "feet", "foot", "ft", "mph"] {
            if cleaned.hasSuffix(suffix) {
                cleaned = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    private static func escapeField(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return field
    }

    private static func formatDecimalForCSV(_ value: Double, maxFractionDigits: Int) -> String {
        guard value.isFinite else { return "0" }
        if value.rounded() == value, let exactInt = Int64(exactly: value) {
            return String(exactInt)
        }
        let formatted = String(format: "%.\(maxFractionDigits)f", value)
        // Trim trailing zeroes after decimal point
        var result = formatted
        while result.contains(".") && (result.hasSuffix("0") || result.hasSuffix(".")) {
            result.removeLast()
        }
        return result
    }

    /// Strict RFC 4180 parser supporting quoted fields, escaped quotes, and embedded line breaks.
    private static func parseRFC4180Rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.isEmpty {
                    inQuotes = true
                } else if ch == "," {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r\n" || ch == "\r" || ch == "\n" {
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }

        return rows
    }
}
