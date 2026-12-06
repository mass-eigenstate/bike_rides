import BikeRidesCore
import Foundation
import Testing

@Suite("Ride Model & Formatting Tests")
struct RideModelTests {
    @Test("Average speed calculates miles per hour from distance and elapsed minutes")
    func averageSpeedCalculation() throws {
        let ride = Ride(
            date: try #require(RideDate(year: 2026, month: 6, day: 15)),
            rider: "Alex",
            environment: .outdoor,
            startLocation: "Central Park",
            bike: "Cannondale SuperSix",
            distanceMiles: 30.0,
            elevationFeet: 1200,
            elapsedMinutes: 90,
            stravaURL: "https://www.strava.com/activities/12345"
        )

        let speed = try #require(ride.averageSpeedMph)
        #expect(abs(speed - 20.0) < 0.0001)
    }

    @Test("Average speed is nil when elapsed time is zero")
    func averageSpeedZeroElapsed() {
        let ride = Ride(distanceMiles: 12.5, elapsedMinutes: 0)
        #expect(ride.averageSpeedMph == nil)
        #expect(RideFormatters.formatSpeed(ride.averageSpeedMph) == "—")
    }

    @Test("RideDate validates calendar dates including leap years")
    func rideDateValidation() {
        #expect(RideDate(year: 2024, month: 2, day: 29) != nil)
        #expect(RideDate(year: 2026, month: 2, day: 29) == nil)
        #expect(RideDate(year: 2026, month: 4, day: 31) == nil)
        #expect(RideDate(year: 2026, month: 13, day: 1) == nil)
    }

    @Test("RideDate parses ISO, US slash, and timestamp formats")
    func rideDateParsing() throws {
        let expected = try #require(RideDate(year: 2026, month: 7, day: 4))
        #expect(RideDate.parse("2026-07-04") == expected)
        #expect(RideDate.parse("2026/07/04") == expected)
        #expect(RideDate.parse("7/4/2026") == expected)
        #expect(RideDate.parse("07/04/2026") == expected)
        #expect(RideDate.parse("2026-07-04T08:30:00Z") == expected)
        #expect(RideDate.parse("not-a-date") == nil)
    }

    @Test("Strava URL validation accepts blank and http/https URLs and rejects invalid ones")
    func stravaURLValidation() {
        #expect(Ride.isValidOptionalStravaURL(""))
        #expect(Ride.isValidOptionalStravaURL("   "))
        #expect(Ride.isValidOptionalStravaURL("https://www.strava.com/activities/999"))
        #expect(Ride.isValidOptionalStravaURL("http://strava.com/activities/1"))
        #expect(!Ride.isValidOptionalStravaURL("strava.com/activities/1"))
        #expect(!Ride.isValidOptionalStravaURL("ftp://strava.com/activities/1"))
        #expect(!Ride.isValidOptionalStravaURL("not a url"))
    }

    @Test("Formatters render elapsed HH:MM and summary hours/minutes cleanly")
    func formatters() {
        #expect(RideFormatters.formatElapsedHHMM(0) == "0:00")
        #expect(RideFormatters.formatElapsedHHMM(45) == "0:45")
        #expect(RideFormatters.formatElapsedHHMM(95) == "1:35")
        #expect(RideFormatters.formatElapsedHHMM(605) == "10:05")

        #expect(RideFormatters.formatDurationHoursMinutes(0) == "0h 0m")
        #expect(RideFormatters.formatDurationHoursMinutes(135) == "2h 15m")
        #expect(RideFormatters.formatDurationHoursMinutes(905) == "15h 5m")
    }

    @Test("Ride sanitizes non-finite and negative numeric values")
    func rideSanitizesNonFiniteValues() {
        let infRide = Ride(distanceMiles: .infinity, elevationFeet: -.infinity, elapsedMinutes: -15)
        #expect(infRide.distanceMiles == 0)
        #expect(infRide.elevationFeet == 0)
        #expect(infRide.elapsedMinutes == 0)
        #expect(infRide.averageSpeedMph == nil)

        let nanRide = Ride(distanceMiles: .nan, elevationFeet: -250, elapsedMinutes: 60)
        #expect(nanRide.distanceMiles == 0)
        #expect(nanRide.elevationFeet == 0)
        #expect(nanRide.averageSpeedMph == 0)
    }

    @Test("RideDate parses 2-digit years and named-month fallback formats")
    func rideDateTwoDigitAndNamedMonths() throws {
        #expect(RideDate.parse("3/29/25") == RideDate(year: 2025, month: 3, day: 29))
        #expect(RideDate.parse("11/23/26") == RideDate(year: 2026, month: 11, day: 23))
        #expect(RideDate.parse("2/29/24") == RideDate(year: 2024, month: 2, day: 29))
        #expect(RideDate.parse("2/29/25") == nil)

        let nov30 = try #require(RideDate(year: 2026, month: 11, day: 30))
        #expect(RideDate.parse("Nov 30, 2026") == nov30)
        #expect(RideDate.parse("30 Nov 2026") == nov30)
        #expect(RideDate.parse("November 30, 2026") == nov30)
    }

    @Test("RideDate Codable round-trips as ISO-8601 string and rejects invalid strings")
    func rideDateCodable() throws {
        let original = try #require(RideDate(year: 2026, month: 4, day: 9))
        let encoded = try JSONEncoder().encode(original)
        #expect(String(data: encoded, encoding: .utf8) == "\"2026-04-09\"")

        let decoded = try JSONDecoder().decode(RideDate.self, from: encoded)
        #expect(decoded == original)

        let invalidData = Data("\"2026-02-30\"".utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(RideDate.self, from: invalidData)
        }
    }
}
