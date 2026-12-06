import BikeRidesCore
import Testing

@Suite("Ride Filtering & Summary Tests")
struct RideFilterAndSummaryTests {
    private static func sampleRides() throws -> [Ride] {
        [
            Ride(
                date: try #require(RideDate(year: 2025, month: 7, day: 10)),
                rider: "Alice",
                environment: .outdoor,
                startLocation: "Boulder",
                bike: "Trek Domane",
                distanceMiles: 25.0,
                elevationFeet: 1500,
                elapsedMinutes: 90
            ),
            Ride(
                date: try #require(RideDate(year: 2026, month: 7, day: 12)),
                rider: "Bob",
                environment: .indoor,
                startLocation: "Garage",
                bike: "Wahoo KICKR",
                distanceMiles: 15.0,
                elevationFeet: 400,
                elapsedMinutes: 45
            ),
            Ride(
                date: try #require(RideDate(year: 2026, month: 9, day: 3)),
                rider: "Alice",
                environment: .outdoor,
                startLocation: "Golden",
                bike: "Specialized Diverge",
                distanceMiles: 40.0,
                elevationFeet: 3200,
                elapsedMinutes: 165
            ),
            Ride(
                date: try #require(RideDate(year: 2026, month: 9, day: 18)),
                rider: "Alice",
                environment: .outdoor,
                startLocation: "Boulder",
                bike: "Trek Domane",
                distanceMiles: 20.0,
                elevationFeet: 900,
                elapsedMinutes: 70
            ),
        ]
    }

    @Test("Filter by year, month, rider, bike, and combinations")
    func filterCombinations() throws {
        let rides = try Self.sampleRides()

        // Year only
        let year2026 = RideFilter(year: 2026).apply(to: rides)
        #expect(year2026.count == 3)

        // Month only (across multiple years)
        let julyAcrossYears = RideFilter(month: 7).apply(to: rides)
        #expect(julyAcrossYears.count == 2)

        // Year + Month
        let july2026 = RideFilter(year: 2026, month: 7).apply(to: rides)
        #expect(july2026.count == 1)
        #expect(july2026[0].rider == "Bob")

        // Rider (case-insensitive)
        let aliceRides = RideFilter(rider: "alice").apply(to: rides)
        #expect(aliceRides.count == 3)

        // Bike
        let domaneRides = RideFilter(bike: "Trek Domane").apply(to: rides)
        #expect(domaneRides.count == 2)

        // Combined Year + Month + Rider + Bike
        let exact = RideFilter(year: 2026, month: 9, rider: "Alice", bike: "Trek Domane").apply(to: rides)
        #expect(exact.count == 1)
        #expect(exact[0].distanceMiles == 20.0)

        // No match
        let none = RideFilter(year: 2024).apply(to: rides)
        #expect(none.isEmpty)
    }

    @Test("Summary computes totals and hours/minutes rollover accurately")
    func summaryTotals() throws {
        let rides = try Self.sampleRides()
        let summary = RideSummary(rides: rides)

        #expect(summary.rideCount == 4)
        #expect(abs(summary.totalDistanceMiles - 100.0) < 0.0001)
        #expect(abs(summary.totalElevationFeet - 6000.0) < 0.0001)
        // 90 + 45 + 165 + 70 = 370 minutes = 6h 10m
        #expect(summary.totalElapsedMinutes == 370)
        #expect(summary.totalHours == 6)
        #expect(summary.remainingMinutes == 10)
        #expect(RideFormatters.formatDurationHoursMinutes(summary.totalElapsedMinutes) == "6h 10m")

        // Filtered summary reflects only displayed rides
        let filtered = RideFilter(year: 2026, rider: "Alice").apply(to: rides)
        let filteredSummary = RideSummary(rides: filtered)
        #expect(filteredSummary.rideCount == 2)
        #expect(abs(filteredSummary.totalDistanceMiles - 60.0) < 0.0001)
        #expect(abs(filteredSummary.totalElevationFeet - 4100.0) < 0.0001)
        // 165 + 70 = 235 minutes = 3h 55m
        #expect(filteredSummary.totalHours == 3)
        #expect(filteredSummary.remainingMinutes == 55)
    }

    @Test("Available filter options extract distinct sorted years, riders, and bikes")
    func availableOptions() throws {
        let rides = try Self.sampleRides()
        #expect(RideFilter.availableYears(from: rides) == [2026, 2025])
        #expect(RideFilter.availableRiders(from: rides) == ["Alice", "Bob"])
        #expect(RideFilter.availableBikes(from: rides) == ["Specialized Diverge", "Trek Domane", "Wahoo KICKR"])
    }

    @Test("Filter supports ride environment and free-text search with reset")
    func environmentAndSearchFiltering() throws {
        let rides = try Self.sampleRides()

        let indoorRides = RideFilter(environment: .indoor).apply(to: rides)
        #expect(indoorRides.count == 1)
        #expect(indoorRides[0].rider == "Bob")

        let outdoorRides = RideFilter(environment: .outdoor).apply(to: rides)
        #expect(outdoorRides.count == 3)

        let boulderSearch = RideFilter(searchText: "  boulder ").apply(to: rides)
        #expect(boulderSearch.count == 2)

        let bikeSearch = RideFilter(searchText: "diverge").apply(to: rides)
        #expect(bikeSearch.count == 1)
        #expect(bikeSearch[0].startLocation == "Golden")

        let dateSearch = RideFilter(searchText: "2025-07").apply(to: rides)
        #expect(dateSearch.count == 1)
        #expect(dateSearch[0].date.year == 2025)

        var filter = RideFilter(searchText: "   ")
        #expect(!filter.isActive)
        filter.environment = .outdoor
        #expect(filter.isActive)
        filter.reset()
        #expect(!filter.isActive)
        #expect(filter.environment == nil)
        #expect(filter.searchText.isEmpty)
    }
}
