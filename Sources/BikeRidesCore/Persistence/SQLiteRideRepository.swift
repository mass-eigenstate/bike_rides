import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Thread-safe SQLite3-backed repository for persisting bicycle rides locally.
public final class SQLiteRideRepository: RideRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var db: OpaquePointer?
    public let databasePath: String

    /// Returns the standard macOS Application Support path for the BikeRides SQLite database.
    public static func defaultDatabaseURL() throws -> URL {
        let fileManager = FileManager.default
        guard let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw RideRepositoryError.directoryCreationFailed("Unable to locate Application Support directory.")
        }
        let appDir = appSupport.appendingPathComponent("BikeRides", isDirectory: true)
        do {
            try fileManager.createDirectory(at: appDir, withIntermediateDirectories: true)
        } catch {
            throw RideRepositoryError.directoryCreationFailed(error.localizedDescription)
        }
        return appDir.appendingPathComponent("rides.sqlite", isDirectory: false)
    }

    /// Opens (or creates) a SQLite database at the given file path, or `":memory:"` for in-memory tests.
    public init(path: String) throws {
        self.databasePath = path
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(path, &handle, flags, nil)
        guard result == SQLITE_OK, let openedDB = handle else {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error (\(result))"
            if let handle { sqlite3_close(handle) }
            throw RideRepositoryError.cannotOpenDatabase(message)
        }
        self.db = openedDB

        do {
            try configureAndMigrateLocked()
        } catch {
            sqlite3_close(openedDB)
            self.db = nil
            throw error
        }
    }

    /// Convenience initializer using a file `URL`.
    public convenience init(url: URL) throws {
        try self.init(path: url.path)
    }

    deinit {
        lock.lock()
        defer { lock.unlock() }
        if let db {
            sqlite3_close(db)
            self.db = nil
        }
    }

    public func fetchAll() throws -> [Ride] {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }

        let sql = """
        SELECT id, ride_date, rider, environment, start_location, bike,
               distance_miles, elevation_feet, elapsed_minutes, strava_url
        FROM rides
        ORDER BY ride_date DESC, rider COLLATE NOCASE ASC;
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw lastErrorLocked()
        }
        defer { sqlite3_finalize(stmt) }

        var rides: [Ride] = []
        while true {
            let stepResult = sqlite3_step(stmt)
            if stepResult == SQLITE_ROW {
                let idString = columnString(stmt, index: 0)
                let dateString = columnString(stmt, index: 1)
                let rider = columnString(stmt, index: 2)
                let envString = columnString(stmt, index: 3)
                let startLocation = columnString(stmt, index: 4)
                let bike = columnString(stmt, index: 5)
                let distanceMiles = sqlite3_column_double(stmt, 6)
                let elevationFeet = sqlite3_column_double(stmt, 7)
                let elapsedMinutes = Int(sqlite3_column_int64(stmt, 8))
                let stravaURL = columnString(stmt, index: 9)

                let id = UUID(uuidString: idString) ?? UUID()
                let rideDate = RideDate.parse(dateString) ?? .today
                let environment = RideEnvironment(rawValue: envString) ?? .outdoor

                rides.append(
                    Ride(
                        id: id,
                        date: rideDate,
                        rider: rider,
                        environment: environment,
                        startLocation: startLocation,
                        bike: bike,
                        distanceMiles: distanceMiles,
                        elevationFeet: elevationFeet,
                        elapsedMinutes: elapsedMinutes,
                        stravaURL: stravaURL
                    )
                )
            } else if stepResult == SQLITE_DONE {
                break
            } else {
                throw lastErrorLocked()
            }
        }
        return rides
    }

    public func insert(_ ride: Ride) throws {
        lock.lock()
        defer { lock.unlock() }
        try insertLocked(ride)
    }

    public func update(_ ride: Ride) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }

        let sql = """
        UPDATE rides
        SET ride_date = ?,
            rider = ?,
            environment = ?,
            start_location = ?,
            bike = ?,
            distance_miles = ?,
            elevation_feet = ?,
            elapsed_minutes = ?,
            strava_url = ?
        WHERE id = ?;
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw lastErrorLocked()
        }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: ride.date.isoString)
        bindText(stmt, index: 2, value: ride.rider)
        bindText(stmt, index: 3, value: ride.environment.rawValue)
        bindText(stmt, index: 4, value: ride.startLocation)
        bindText(stmt, index: 5, value: ride.bike)
        sqlite3_bind_double(stmt, 6, ride.distanceMiles)
        sqlite3_bind_double(stmt, 7, ride.elevationFeet)
        sqlite3_bind_int64(stmt, 8, Int64(ride.elapsedMinutes))
        bindText(stmt, index: 9, value: ride.stravaURL)
        bindText(stmt, index: 10, value: ride.id.uuidString)

        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw lastErrorLocked()
        }
        if sqlite3_changes(db) == 0 {
            throw RideRepositoryError.rideNotFound(ride.id)
        }
    }

    public func delete(id: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }

        let sql = "DELETE FROM rides WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw lastErrorLocked()
        }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: id.uuidString)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw lastErrorLocked()
        }
    }

    public func delete(ids: [UUID]) throws {
        guard !ids.isEmpty else { return }

        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }

        try executeLocked("BEGIN IMMEDIATE TRANSACTION;")
        do {
            let sql = "DELETE FROM rides WHERE id = ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                throw lastErrorLocked()
            }
            defer { sqlite3_finalize(stmt) }

            for id in ids {
                sqlite3_reset(stmt)
                sqlite3_clear_bindings(stmt)
                bindText(stmt, index: 1, value: id.uuidString)
                guard sqlite3_step(stmt) == SQLITE_DONE else {
                    throw lastErrorLocked()
                }
            }
            try executeLocked("COMMIT;")
        } catch {
            try? executeLocked("ROLLBACK;")
            throw error
        }
    }

    public func importRides(_ rides: [Ride], mode: ImportMode) throws {
        lock.lock()
        defer { lock.unlock() }

        try executeLocked("BEGIN IMMEDIATE TRANSACTION;")
        do {
            if mode == .replace {
                try executeLocked("DELETE FROM rides;")
            }
            for ride in rides {
                try insertLocked(ride)
            }
            try executeLocked("COMMIT;")
        } catch {
            try? executeLocked("ROLLBACK;")
            throw error
        }
    }

    // MARK: - Private Helpers

    private func configureAndMigrateLocked() throws {
        if databasePath != ":memory:" {
            try executeLocked("PRAGMA journal_mode = WAL;")
        }
        try executeLocked("PRAGMA foreign_keys = ON;")

        let schemaSQL = """
        CREATE TABLE IF NOT EXISTS rides (
            id TEXT PRIMARY KEY NOT NULL,
            ride_date TEXT NOT NULL,
            rider TEXT NOT NULL,
            environment TEXT NOT NULL,
            start_location TEXT NOT NULL,
            bike TEXT NOT NULL,
            distance_miles REAL NOT NULL,
            elevation_feet REAL NOT NULL,
            elapsed_minutes INTEGER NOT NULL,
            strava_url TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_rides_date ON rides(ride_date DESC);
        CREATE INDEX IF NOT EXISTS idx_rides_rider ON rides(rider);
        CREATE INDEX IF NOT EXISTS idx_rides_bike ON rides(bike);
        PRAGMA user_version = 1;
        """
        try executeLocked(schemaSQL)
    }

    private func insertLocked(_ ride: Ride) throws {
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }

        let sql = """
        INSERT INTO rides (
            id, ride_date, rider, environment, start_location, bike,
            distance_miles, elevation_feet, elapsed_minutes, strava_url
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw lastErrorLocked()
        }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: ride.id.uuidString)
        bindText(stmt, index: 2, value: ride.date.isoString)
        bindText(stmt, index: 3, value: ride.rider)
        bindText(stmt, index: 4, value: ride.environment.rawValue)
        bindText(stmt, index: 5, value: ride.startLocation)
        bindText(stmt, index: 6, value: ride.bike)
        sqlite3_bind_double(stmt, 7, ride.distanceMiles)
        sqlite3_bind_double(stmt, 8, ride.elevationFeet)
        sqlite3_bind_int64(stmt, 9, Int64(ride.elapsedMinutes))
        bindText(stmt, index: 10, value: ride.stravaURL)

        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw lastErrorLocked()
        }
    }

    private func executeLocked(_ sql: String) throws {
        guard let db else { throw RideRepositoryError.cannotOpenDatabase("Database is closed.") }
        var errMsg: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if result != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            if let errMsg { sqlite3_free(errMsg) }
            throw RideRepositoryError.sqlError(message)
        }
    }

    private func lastErrorLocked() -> RideRepositoryError {
        guard let db else { return .cannotOpenDatabase("Database is closed.") }
        return .sqlError(String(cString: sqlite3_errmsg(db)))
    }

    private func bindText(_ stmt: OpaquePointer?, index: Int32, value: String) {
        _ = value.withCString { cStr in
            sqlite3_bind_text(stmt, index, cStr, -1, sqliteTransient)
        }
    }

    private func columnString(_ stmt: OpaquePointer?, index: Int32) -> String {
        guard let ptr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: ptr)
    }
}
