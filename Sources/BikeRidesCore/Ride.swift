import Foundation

/// Whether a bicycle ride took place outdoors or indoors.
public enum RideEnvironment: String, CaseIterable, Codable, Sendable, Comparable, Identifiable {
    case outdoor = "Outdoor"
    case indoor = "Indoor"

    public var id: String { rawValue }

    public static func < (lhs: RideEnvironment, rhs: RideEnvironment) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Flexibly parses a ride environment string from CSV or user data.
    public static func parse(_ raw: String, columnIsIndoorFlag: Bool = false) -> RideEnvironment? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }

        if columnIsIndoorFlag {
            if ["true", "yes", "y", "1", "indoor", "in"].contains(normalized) {
                return .indoor
            }
            if ["false", "no", "n", "0", "outdoor", "out"].contains(normalized) {
                return .outdoor
            }
        }

        if normalized.contains("indoor")
            || normalized == "in"
            || normalized.contains("trainer")
            || normalized.contains("virtual")
            || normalized.contains("zwift")
            || normalized.contains("peloton")
            || normalized.contains("spin") {
            return .indoor
        }

        if normalized.contains("outdoor")
            || normalized == "out"
            || normalized.contains("road")
            || normalized.contains("gravel")
            || normalized.contains("trail")
            || normalized.contains("mountain")
            || normalized == "mtb" {
            return .outdoor
        }

        return nil
    }
}

/// A single recorded bicycle ride.
public struct Ride: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var date: RideDate
    public var rider: String
    public var environment: RideEnvironment
    public var startLocation: String
    public var bike: String
    public var distanceMiles: Double
    public var elevationFeet: Double
    public var elapsedMinutes: Int
    public var stravaURL: String

    public init(
        id: UUID = UUID(),
        date: RideDate = .today,
        rider: String = "",
        environment: RideEnvironment = .outdoor,
        startLocation: String = "",
        bike: String = "",
        distanceMiles: Double = 0,
        elevationFeet: Double = 0,
        elapsedMinutes: Int = 0,
        stravaURL: String = ""
    ) {
        self.id = id
        self.date = date
        self.rider = rider
        self.environment = environment
        self.startLocation = startLocation
        self.bike = bike
        self.distanceMiles = distanceMiles.isFinite ? max(0, distanceMiles) : 0
        self.elevationFeet = elevationFeet.isFinite ? max(0, elevationFeet) : 0
        self.elapsedMinutes = max(0, elapsedMinutes)
        self.stravaURL = stravaURL
    }

    /// Calculated average speed in miles per hour, or `nil` when elapsed time is zero.
    public var averageSpeedMph: Double? {
        guard elapsedMinutes > 0 else { return nil }
        let hours = Double(elapsedMinutes) / 60.0
        let speed = distanceMiles / hours
        return speed.isFinite ? speed : nil
    }

    /// Non-optional sort key for SwiftUI `Table` sorting (puts rides without speed at `-1`).
    public var sortableAverageSpeedMph: Double {
        averageSpeedMph ?? -1.0
    }

    /// Validated `http` or `https` URL for Strava, or `nil` if blank or invalid.
    public var validStravaURL: URL? {
        Self.validatedURL(from: stravaURL)
    }

    /// Validates an optional URL string (empty is considered valid; non-empty must be http/https with host).
    public static func validatedURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty
        else {
            return nil
        }
        return url
    }

    /// Returns whether a user-entered Strava URL string is either empty or a valid http/https URL.
    public static func isValidOptionalStravaURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || validatedURL(from: trimmed) != nil
    }

    /// Normalized content key used to detect duplicate rides regardless of UUID.
    public var duplicateKey: RideDuplicateKey {
        RideDuplicateKey(ride: self)
    }
}

/// Normalized, UUID-independent ride signature for duplicate detection during CSV import.
public struct RideDuplicateKey: Hashable, Sendable {
    public let date: RideDate
    public let rider: String
    public let environment: RideEnvironment
    public let startLocation: String
    public let bike: String
    public let distanceHundredths: Int64
    public let elevationTenths: Int64
    public let elapsedMinutes: Int
    public let stravaURL: String

    public init(ride: Ride) {
        self.date = ride.date
        self.rider = ride.rider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.environment = ride.environment
        self.startLocation = ride.startLocation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.bike = ride.bike.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.distanceHundredths = Int64(exactly: (ride.distanceMiles * 100).rounded()) ?? Int64.max
        self.elevationTenths = Int64(exactly: (ride.elevationFeet * 10).rounded()) ?? Int64.max
        self.elapsedMinutes = ride.elapsedMinutes
        self.stravaURL = ride.stravaURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
