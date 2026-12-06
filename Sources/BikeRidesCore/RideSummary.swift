import Foundation

/// Aggregate statistics computed over the currently displayed rides.
public struct RideSummary: Equatable, Sendable {
    public let rideCount: Int
    public let totalDistanceMiles: Double
    public let totalElevationFeet: Double
    public let totalElapsedMinutes: Int

    public init(rides: [Ride]) {
        self.rideCount = rides.count
        var distance = 0.0
        var elevation = 0.0
        var minutes = 0
        for ride in rides {
            distance += ride.distanceMiles
            elevation += ride.elevationFeet
            minutes += ride.elapsedMinutes
        }
        self.totalDistanceMiles = distance
        self.totalElevationFeet = elevation
        self.totalElapsedMinutes = minutes
    }

    public var totalHours: Int {
        totalElapsedMinutes / 60
    }

    public var remainingMinutes: Int {
        totalElapsedMinutes % 60
    }

    /// Overall weighted average speed across all displayed rides, or `nil` if total time is 0.
    public var overallAverageSpeedMph: Double? {
        guard totalElapsedMinutes > 0 else { return nil }
        return totalDistanceMiles / (Double(totalElapsedMinutes) / 60.0)
    }
}
