import BikeRidesCore
import Foundation
import Testing

@Suite("SQLite Ride Repository Tests")
struct SQLiteRideRepositoryTests {
    @Test("Insert, fetch, update, and delete round-trip cleanly in SQLite")
    func crudLifecycle() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let initial = Ride(
            date: try #require(RideDate(year: 2026, month: 5, day: 20)),
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Trailhead North",
            bike: "Santa Cruz Stigmata",
            distanceMiles: 32.4,
            elevationFeet: 2150.5,
            elapsedMinutes: 138,
            stravaURL: "https://www.strava.com/activities/555"
        )

        try repo.insert(initial)
        let fetched = try repo.fetchAll()
        #expect(fetched.count == 1)
        #expect(fetched[0] == initial)

        var updated = initial
        updated.environment = .indoor
        updated.distanceMiles = 18.0
        updated.elapsedMinutes = 60
        updated.startLocation = "Basement"
        try repo.update(updated)

        let afterUpdate = try repo.fetchAll()
        #expect(afterUpdate.count == 1)
        #expect(afterUpdate[0] == updated)

        try repo.delete(id: initial.id)
        let afterDelete = try repo.fetchAll()
        #expect(afterDelete.isEmpty)
    }

    @Test("Import supports both append and replace modes transactionally")
    func importModes() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let ride1 = Ride(
            date: try #require(RideDate(year: 2026, month: 1, day: 1)),
            rider: "Alice",
            bike: "Road Bike",
            distanceMiles: 10,
            elapsedMinutes: 40
        )
        let ride2 = Ride(
            date: try #require(RideDate(year: 2026, month: 2, day: 1)),
            rider: "Bob",
            bike: "Gravel Bike",
            distanceMiles: 20,
            elapsedMinutes: 80
        )
        let ride3 = Ride(
            date: try #require(RideDate(year: 2026, month: 3, day: 1)),
            rider: "Carol",
            bike: "MTB",
            distanceMiles: 15,
            elapsedMinutes: 75
        )

        try repo.insert(ride1)
        try repo.importRides([ride2], mode: .append)
        #expect(try repo.fetchAll().count == 2)

        try repo.importRides([ride3], mode: .replace)
        let remaining = try repo.fetchAll()
        #expect(remaining.count == 1)
        #expect(remaining[0].rider == "Carol")
    }

    @Test("Database persists to disk across reopen")
    func diskPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BikeRidesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("test.sqlite")
        let ride = Ride(
            date: try #require(RideDate(year: 2026, month: 11, day: 30)),
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Downtown",
            bike: "Cervelo Caledonia",
            distanceMiles: 45.2,
            elevationFeet: 2800,
            elapsedMinutes: 165,
            stravaURL: "https://www.strava.com/activities/987654"
        )

        do {
            let repo1 = try SQLiteRideRepository(url: dbURL)
            try repo1.insert(ride)
        }

        let repo2 = try SQLiteRideRepository(url: dbURL)
        let reloaded = try repo2.fetchAll()
        #expect(reloaded == [ride])
    }

    @Test("Batch delete removes multiple rides transactionally and handles empty input")
    func batchDelete() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let ride1 = Ride(rider: "Alice", bike: "Road", distanceMiles: 10, elapsedMinutes: 30)
        let ride2 = Ride(rider: "Bob", bike: "Gravel", distanceMiles: 20, elapsedMinutes: 60)
        let ride3 = Ride(rider: "Carol", bike: "MTB", distanceMiles: 15, elapsedMinutes: 50)

        try repo.insert(ride1)
        try repo.insert(ride2)
        try repo.insert(ride3)

        try repo.delete(ids: [])
        #expect(try repo.fetchAll().count == 3)

        try repo.delete(ids: [ride1.id, ride3.id])
        let remaining = try repo.fetchAll()
        #expect(remaining.count == 1)
        #expect(remaining[0].id == ride2.id)
    }
}
