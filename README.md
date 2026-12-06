# BikeRides

A native macOS SwiftUI + AppKit application for recording, filtering, summarizing, and importing/exporting bicycle rides, backed by a local SQLite3 database.

## Features
- **Ride Logging**: Record Date, Rider, Ride Type (Outdoor/Indoor), Starting Location, Bike, Total Distance (miles), Total Climbed (feet), Elapsed Time (`HH:MM`), and Strava URL.
- **Calculated Average Speed**: Automatically calculated in miles per hour (`mph`) and shown both in the list view and live while editing.
- **Sortable List & Multi-Filtering**: Native macOS `Table` with simultaneous filtering by **Year**, **Month**, **Rider**, and **Bike**.
- **Live Summary**: Displays **Ride Count**, **Total Distance (miles)**, **Total Climbed (feet)**, and **Total Time (`Xh Ym`)** for the currently displayed rides.
- **Edit & Delete**: Toolbar actions, right-click context menu, double-click to edit, and menu bar shortcuts (`⌘N`, `⌘E`, `⌘⌫`).
- **CSV Import & Export**: RFC 4180 CSV export (filtered rides by default, or all rides) and flexible-header CSV import with preview (append by default, or replace all).
- **Local SQLite Storage**: Persisted at `~/Library/Application Support/BikeRides/rides.sqlite`.

## Building & Running

### Run Automated Tests
```bash
./scripts/run_tests.sh
```

### Build & Launch Standalone `BikeRides.app` Bundle
```bash
./scripts/build_app.sh
open dist/BikeRides.app
```

> A standard `Package.swift` manifest is also included for Xcode or fresh SwiftPM installations (`swift test` / `swift run BikeRidesApp`). The helper scripts in `scripts/` compile directly with `swiftc` so builds and tests work even with Command Line Tools only.
