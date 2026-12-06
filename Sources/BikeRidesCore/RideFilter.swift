import Foundation

/// Active filter criteria for the ride list view.
public struct RideFilter: Hashable, Sendable {
    public var year: Int?
    public var month: Int?
    public var rider: String?
    public var bike: String?
    public var environment: RideEnvironment?
    public var searchText: String

    public init(
        year: Int? = nil,
        month: Int? = nil,
        rider: String? = nil,
        bike: String? = nil,
        environment: RideEnvironment? = nil,
        searchText: String = ""
    ) {
        self.year = year
        self.month = month
        self.rider = rider
        self.bike = bike
        self.environment = environment
        self.searchText = searchText
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether at least one filter criterion is currently applied.
    public var isActive: Bool {
        year != nil
            || month != nil
            || rider != nil
            || bike != nil
            || environment != nil
            || !trimmedSearchText.isEmpty
    }

    /// Clears all active filters.
    public mutating func reset() {
        year = nil
        month = nil
        rider = nil
        bike = nil
        environment = nil
        searchText = ""
    }

    /// Evaluates whether a ride satisfies all active filter criteria.
    public func matches(_ ride: Ride) -> Bool {
        if let year, ride.date.year != year {
            return false
        }
        if let month, ride.date.month != month {
            return false
        }
        if let rider, ride.rider.localizedCaseInsensitiveCompare(rider) != .orderedSame {
            return false
        }
        if let bike, ride.bike.localizedCaseInsensitiveCompare(bike) != .orderedSame {
            return false
        }
        if let environment, ride.environment != environment {
            return false
        }
        let query = trimmedSearchText
        if !query.isEmpty {
            let matchesAnyField = ride.startLocation.localizedCaseInsensitiveContains(query)
                || ride.rider.localizedCaseInsensitiveContains(query)
                || ride.bike.localizedCaseInsensitiveContains(query)
                || ride.date.isoString.localizedCaseInsensitiveContains(query)
                || ride.environment.rawValue.localizedCaseInsensitiveContains(query)
                || ride.stravaURL.localizedCaseInsensitiveContains(query)
            if !matchesAnyField {
                return false
            }
        }
        return true
    }

    /// Filters a list of rides using this filter.
    public func apply(to rides: [Ride]) -> [Ride] {
        guard isActive else { return rides }
        return rides.filter { matches($0) }
    }

    /// Distinct years present in `rides`, sorted descending (most recent first).
    public static func availableYears(from rides: [Ride]) -> [Int] {
        Array(Set(rides.map(\.date.year))).sorted(by: >)
    }

    /// Distinct non-empty riders present in `rides`, sorted alphabetically.
    public static func availableRiders(from rides: [Ride]) -> [String] {
        distinctTrimmedValues(rides.map(\.rider))
    }

    /// Distinct non-empty bikes present in `rides`, sorted alphabetically.
    public static func availableBikes(from rides: [Ride]) -> [String] {
        distinctTrimmedValues(rides.map(\.bike))
    }

    /// Distinct non-empty starting locations present in `rides`, sorted alphabetically.
    public static func availableLocations(from rides: [Ride]) -> [String] {
        distinctTrimmedValues(rides.map(\.startLocation))
    }

    private static func distinctTrimmedValues(_ values: [String]) -> [String] {
        var seen: [String: String] = [:]
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen[key] == nil {
                seen[key] = trimmed
            }
        }
        return seen.values.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }
}
