import BikeRidesCore
import Foundation
import Testing

private struct FailingRideRepository: RideRepository {
    enum StubError: Error, LocalizedError {
        case failed(String)
        var errorDescription: String? {
            switch self {
            case .failed(let message): return message
            }
        }
    }

    var failFetch = false
    var failWrite = false

    func fetchAll() throws -> [Ride] {
        if failFetch { throw StubError.failed("fetch failed") }
        return []
    }

    func insert(_ ride: Ride) throws {
        if failWrite { throw StubError.failed("insert failed") }
    }

    func update(_ ride: Ride) throws {
        if failWrite { throw StubError.failed("update failed") }
    }

    func delete(id: UUID) throws {
        if failWrite { throw StubError.failed("delete failed") }
    }

    func delete(ids: [UUID]) throws {
        if failWrite { throw StubError.failed("delete failed") }
    }

    func importRides(_ rides: [Ride], mode: ImportMode) throws {
        if failWrite { throw StubError.failed("import failed") }
    }
}

@MainActor
@Suite("RideStoreViewModel Tests")
struct RideStoreViewModelTests {
    @Test("CRUD lifecycle updates rides, selection, editing, and deletion prompts")
    func crudAndSelectionLifecycle() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let vm = RideStoreViewModel(repository: repo)
        #expect(vm.allRides.isEmpty)

        var ride = Ride(
            date: try #require(RideDate(year: 2026, month: 5, day: 10)),
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Home",
            bike: "TrekFX2",
            distanceMiles: 15.0,
            elevationFeet: 500,
            elapsedMinutes: 60
        )

        vm.addRide(ride)
        #expect(vm.allRides.count == 1)
        #expect(vm.selectedRideIDs == [ride.id])
        #expect(vm.selectedRide?.bike == "TrekFX2")

        vm.beginEditingSelectedRide()
        #expect(vm.editingRide?.id == ride.id)

        ride.distanceMiles = 18.5
        ride.bike = "Salsa"
        vm.updateRide(ride)
        #expect(vm.allRides.count == 1)
        #expect(vm.selectedRide?.distanceMiles == 18.5)
        #expect(vm.selectedRide?.bike == "Salsa")

        vm.requestDeleteSelectedRides()
        #expect(vm.ridesPendingDeletion.map(\.id) == [ride.id])

        vm.confirmDelete([ride])
        #expect(vm.allRides.isEmpty)
        #expect(vm.selectedRideIDs.isEmpty)
        #expect(vm.ridesPendingDeletion.isEmpty)
    }

    @Test("Filtering, sorting, summary, and active filter preservation work together")
    func filteringSortingAndActiveFilterPreservation() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let ride2025 = Ride(
            date: try #require(RideDate(year: 2025, month: 6, day: 1)),
            rider: "Alice",
            environment: .outdoor,
            startLocation: "Park",
            bike: "Domane",
            distanceMiles: 20,
            elevationFeet: 1000,
            elapsedMinutes: 80
        )
        let ride2026 = Ride(
            date: try #require(RideDate(year: 2026, month: 7, day: 15)),
            rider: "Bob",
            environment: .indoor,
            startLocation: "Studio",
            bike: "KICKR",
            distanceMiles: 12,
            elevationFeet: 300,
            elapsedMinutes: 45
        )
        try repo.insert(ride2025)
        try repo.insert(ride2026)

        let vm = RideStoreViewModel(repository: repo)
        #expect(vm.filteredAndSortedRides.map(\.id) == [ride2026.id, ride2025.id])

        vm.sortOrder = [KeyPathComparator(\Ride.distanceMiles, order: .forward)]
        #expect(vm.filteredAndSortedRides.map(\.id) == [ride2026.id, ride2025.id])

        vm.filter.year = 2025
        vm.filter.rider = "Alice"
        vm.filter.bike = "Domane"
        #expect(vm.filteredAndSortedRides.count == 1)
        #expect(vm.summary.rideCount == 1)
        #expect(vm.summary.totalDistanceMiles == 20)

        // Deleting the matching ride preserves active filter values in picker option lists
        vm.confirmDelete([ride2025])
        #expect(vm.filteredAndSortedRides.isEmpty)
        #expect(vm.availableYears.contains(2025))
        #expect(vm.availableRiders.contains("Alice"))
        #expect(vm.availableBikes.contains("Domane"))

        vm.clearFilters()
        #expect(!vm.filter.isActive)
        #expect(vm.filteredAndSortedRides.count == 1)
    }

    @Test("CSV import and export workflows update rides, filters, and status banner")
    func csvImportAndExportWorkflow() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BikeRidesVMTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let importURL = tempDir.appendingPathComponent("import.csv")
        let csvInput = """
        Date,Rider,Ride Type,Starting Location,Bike,Distance (mi),Elevation (ft),Elapsed Time (HH:MM)
        2026-08-01,Mike,Outdoor,Home,TrekFX2,14.5,420,0:55
        2026-08-02,Sam,Indoor,Garage,Trainer,10.0,150,0:35
        """
        try csvInput.write(to: importURL, atomically: true, encoding: .utf8)

        let repo = try SQLiteRideRepository(path: ":memory:")
        let vm = RideStoreViewModel(repository: repo)

        vm.prepareCSVImport(from: importURL)
        let pending = try #require(vm.pendingCSVImport)
        #expect(pending.fileName == "import.csv")
        #expect(pending.result.rides.count == 2)

        vm.commitCSVImport(rides: pending.result.rides, mode: .append, skippedDuplicates: 2)
        #expect(vm.pendingCSVImport == nil)
        #expect(vm.allRides.count == 2)
        #expect(vm.statusBannerMessage == "Imported 2 rides (skipped 2 duplicates).")

        // Filtered export exports only matching rides
        vm.filter.rider = "Mike"
        let filteredExportURL = tempDir.appendingPathComponent("filtered.csv")
        vm.exportCSV(filteredOnly: true, to: filteredExportURL)
        let filteredCSV = try String(contentsOf: filteredExportURL, encoding: .utf8)
        #expect(filteredCSV.contains("Mike"))
        #expect(!filteredCSV.contains("Sam"))
        #expect(vm.statusBannerMessage == "Exported 1 filtered ride to filtered.csv.")

        // Replace import resets filters and selection
        if let firstID = vm.allRides.first?.id {
            vm.selectedRideIDs = [firstID]
        }
        let replacementRide = Ride(
            date: try #require(RideDate(year: 2026, month: 9, day: 1)),
            rider: "Carol",
            bike: "Gravel",
            distanceMiles: 30,
            elapsedMinutes: 120
        )
        vm.commitCSVImport(rides: [replacementRide], mode: .replace)
        #expect(!vm.filter.isActive)
        #expect(vm.selectedRideIDs.isEmpty)
        #expect(vm.allRides.count == 1)
        #expect(vm.statusBannerMessage == "Replaced ride log with 1 ride.")
    }

    @Test("Repository failures surface user-facing error messages")
    func repositoryFailuresSurfaceErrorMessage() throws {
        let failingFetchVM = RideStoreViewModel(repository: FailingRideRepository(failFetch: true))
        #expect(failingFetchVM.errorMessage == "fetch failed")

        let vm = RideStoreViewModel(repository: FailingRideRepository(failFetch: false, failWrite: true))
        #expect(vm.errorMessage == nil)

        let sample = Ride(rider: "Alex", bike: "Road", distanceMiles: 10, elapsedMinutes: 30)
        vm.addRide(sample)
        #expect(vm.errorMessage == "insert failed")

        vm.errorMessage = nil
        vm.updateRide(sample)
        #expect(vm.errorMessage == "update failed")

        vm.errorMessage = nil
        vm.confirmDelete([sample])
        #expect(vm.errorMessage == "delete failed")

        vm.errorMessage = nil
        vm.commitCSVImport(rides: [sample], mode: .append)
        #expect(vm.errorMessage == "import failed")
    }

    @Test("Multi-selection respects active filters and deletes multiple rides cleanly")
    func multiSelectionAndBulkDelete() throws {
        let repo = try SQLiteRideRepository(path: ":memory:")
        let ride1 = Ride(
            date: try #require(RideDate(year: 2026, month: 5, day: 1)),
            rider: "Mike",
            bike: "TrekFX2",
            distanceMiles: 10,
            elapsedMinutes: 40
        )
        let ride2 = Ride(
            date: try #require(RideDate(year: 2026, month: 5, day: 2)),
            rider: "Mike",
            bike: "Salsa",
            distanceMiles: 15,
            elapsedMinutes: 55
        )
        let ride3 = Ride(
            date: try #require(RideDate(year: 2026, month: 5, day: 3)),
            rider: "Sam",
            bike: "Road",
            distanceMiles: 25,
            elapsedMinutes: 80
        )
        try repo.insert(ride1)
        try repo.insert(ride2)
        try repo.insert(ride3)

        let vm = RideStoreViewModel(repository: repo)
        vm.selectedRideIDs = [ride1.id, ride2.id, ride3.id]
        #expect(vm.selectedRides.count == 3)
        #expect(vm.selectedRide == nil)

        // Filtering hides ride3, so selectedRides only targets visible selected rides
        vm.filter.rider = "Mike"
        #expect(Set(vm.selectedRides.map(\.id)) == Set([ride1.id, ride2.id]))

        vm.requestDeleteSelectedRides()
        #expect(Set(vm.ridesPendingDeletion.map(\.id)) == Set([ride1.id, ride2.id]))

        vm.confirmDelete(vm.ridesPendingDeletion)
        #expect(vm.ridesPendingDeletion.isEmpty)
        #expect(vm.statusBannerMessage == "Deleted 2 rides.")
        #expect(vm.allRides.map(\.id) == [ride3.id])
        #expect(vm.selectedRideIDs == [ride3.id])
    }
}
