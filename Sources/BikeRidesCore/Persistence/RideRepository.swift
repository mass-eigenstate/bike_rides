import Foundation

/// How imported CSV rides should be combined with existing stored rides.
public enum ImportMode: String, CaseIterable, Sendable, Identifiable {
    case append
    case replace

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .append: return "Append to existing rides"
        case .replace: return "Replace all existing rides"
        }
    }
}

/// Errors thrown by ride storage operations.
public enum RideRepositoryError: Error, LocalizedError, Sendable {
    case cannotOpenDatabase(String)
    case sqlError(String)
    case rideNotFound(UUID)
    case directoryCreationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .cannotOpenDatabase(let message):
            return "Could not open ride database: \(message)"
        case .sqlError(let message):
            return "Database error: \(message)"
        case .rideNotFound(let id):
            return "Ride with ID \(id.uuidString) was not found."
        case .directoryCreationFailed(let message):
            return "Could not create application data directory: \(message)"
        }
    }
}

/// Persistence interface for storing and querying bicycle rides.
public protocol RideRepository: Sendable {
    func fetchAll() throws -> [Ride]
    func insert(_ ride: Ride) throws
    func update(_ ride: Ride) throws
    func delete(id: UUID) throws
    func delete(ids: [UUID]) throws
    func importRides(_ rides: [Ride], mode: ImportMode) throws
}
