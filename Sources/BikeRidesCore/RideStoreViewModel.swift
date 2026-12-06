import Foundation
import Observation

/// Pending CSV import data ready for user confirmation in the preview sheet.
public struct PendingCSVImport: Identifiable, Sendable {
    public let id: UUID
    public let fileName: String
    public let result: CSVImportResult

    public init(id: UUID = UUID(), fileName: String, result: CSVImportResult) {
        self.id = id
        self.fileName = fileName
        self.result = result
    }
}

/// Main-actor observable state container driving the BikeRides macOS GUI.
@MainActor
@Observable
public final class RideStoreViewModel {
    private let repository: any RideRepository

    public var allRides: [Ride] = []
    public var filter = RideFilter()
    public var sortOrder: [KeyPathComparator<Ride>] = [
        KeyPathComparator(\Ride.date, order: .reverse)
    ]
    public var selectedRideIDs: Set<Ride.ID> = []

    // UI presentation state
    public var isPresentingAddSheet = false
    public var editingRide: Ride?
    public var ridesPendingDeletion: [Ride] = []
    public var pendingCSVImport: PendingCSVImport?
    public var errorMessage: String?
    public var statusBannerMessage: String?

    public init(repository: any RideRepository) {
        self.repository = repository
        loadRides()
    }

    // MARK: - Derived Data

    public var filteredAndSortedRides: [Ride] {
        let filtered = filter.apply(to: allRides)
        return filtered.sorted(using: sortOrder)
    }

    public var summary: RideSummary {
        RideSummary(rides: filteredAndSortedRides)
    }

    public var selectedRides: [Ride] {
        guard !selectedRideIDs.isEmpty else { return [] }
        return filteredAndSortedRides.filter { selectedRideIDs.contains($0.id) }
    }

    public var selectedRide: Ride? {
        let selected = selectedRides
        return selected.count == 1 ? selected[0] : nil
    }

    public var availableYears: [Int] {
        var years = RideFilter.availableYears(from: allRides)
        if let activeYear = filter.year, !years.contains(activeYear) {
            years.append(activeYear)
            years.sort(by: >)
        }
        return years
    }

    public var availableRiders: [String] {
        var riders = RideFilter.availableRiders(from: allRides)
        if let activeRider = filter.rider,
           !riders.contains(where: { $0.localizedCaseInsensitiveCompare(activeRider) == .orderedSame }) {
            riders.append(activeRider)
            riders.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
        return riders
    }

    public var availableBikes: [String] {
        var bikes = RideFilter.availableBikes(from: allRides)
        if let activeBike = filter.bike,
           !bikes.contains(where: { $0.localizedCaseInsensitiveCompare(activeBike) == .orderedSame }) {
            bikes.append(activeBike)
            bikes.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
        return bikes
    }

    public var knownLocations: [String] {
        RideFilter.availableLocations(from: allRides)
    }

    // MARK: - Persistence Actions

    public func loadRides() {
        do {
            allRides = try repository.fetchAll()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func addRide(_ ride: Ride) {
        do {
            try repository.insert(ride)
            allRides = try repository.fetchAll()
            selectedRideIDs = [ride.id]
            statusBannerMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func updateRide(_ ride: Ride) {
        do {
            try repository.update(ride)
            allRides = try repository.fetchAll()
            selectedRideIDs = [ride.id]
            statusBannerMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func requestDeleteSelectedRides() {
        let targets = selectedRides
        guard !targets.isEmpty else { return }
        ridesPendingDeletion = targets
    }

    public func requestDelete(_ rides: [Ride]) {
        guard !rides.isEmpty else { return }
        ridesPendingDeletion = rides
    }

    public func confirmDelete(_ rides: [Ride]) {
        guard !rides.isEmpty else {
            ridesPendingDeletion = []
            return
        }
        let ids = rides.map(\.id)
        do {
            try repository.delete(ids: ids)
            selectedRideIDs.subtract(Set(ids))
            allRides = try repository.fetchAll()
            ridesPendingDeletion = []
            if ids.count > 1 {
                statusBannerMessage = "Deleted \(ids.count) rides."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func beginEditingSelectedRide() {
        guard let ride = selectedRide else { return }
        editingRide = ride
    }

    public func clearFilters() {
        filter.reset()
    }

    // MARK: - CSV Import & Export

    public func prepareCSVImport(from url: URL) {
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            let result = try CSVCodec.decode(content)
            pendingCSVImport = PendingCSVImport(
                fileName: url.lastPathComponent,
                result: result
            )
        } catch {
            errorMessage = "Could not read CSV file '\(url.lastPathComponent)': \(error.localizedDescription)"
        }
    }

    public func commitCSVImport(rides: [Ride], mode: ImportMode, skippedDuplicates: Int = 0) {
        do {
            try repository.importRides(rides, mode: mode)
            allRides = try repository.fetchAll()
            if mode == .replace {
                selectedRideIDs.removeAll()
                filter.reset()
            }
            pendingCSVImport = nil
            let verb = mode == .append ? "Imported" : "Replaced ride log with"
            let skippedNote = skippedDuplicates > 0
                ? " (skipped \(skippedDuplicates) \(skippedDuplicates == 1 ? "duplicate" : "duplicates"))"
                : ""
            statusBannerMessage = "\(verb) \(rides.count) \(rides.count == 1 ? "ride" : "rides")\(skippedNote)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func exportCSV(filteredOnly: Bool, to url: URL) {
        let ridesToExport = filteredOnly ? filteredAndSortedRides : allRides.sorted(using: sortOrder)
        let csv = CSVCodec.encode(ridesToExport)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            let scope = filteredOnly && filter.isActive ? "filtered " : ""
            statusBannerMessage = "Exported \(ridesToExport.count) \(scope)\(ridesToExport.count == 1 ? "ride" : "rides") to \(url.lastPathComponent)."
        } catch {
            errorMessage = "Could not export CSV: \(error.localizedDescription)"
        }
    }
}
