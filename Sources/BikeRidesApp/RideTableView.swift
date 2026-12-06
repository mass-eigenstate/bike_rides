import AppKit
import BikeRidesCore
import SwiftUI

/// Multi-column sortable native macOS Table displaying bicycle rides.
struct RideTableView: View {
    let rides: [Ride]
    let totalRideCount: Int
    let isFiltered: Bool
    @Binding var selection: Set<Ride.ID>
    @Binding var sortOrder: [KeyPathComparator<Ride>]

    let onAddRide: () -> Void
    let onEditRide: (Ride) -> Void
    let onDeleteRides: ([Ride]) -> Void
    let onImportCSV: () -> Void
    let onClearFilters: () -> Void

    var body: some View {
        Group {
            if rides.isEmpty {
                emptyStateView
            } else {
                tableView
            }
        }
    }

    private var tableView: some View {
        Table(rides, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Date", value: \.date) { ride in
                Text(ride.date.isoString)
                    .monospacedDigit()
            }
            .width(min: 88, ideal: 98, max: 115)

            TableColumn("Rider", sortUsing: KeyPathComparator(\Ride.rider, comparator: .localizedStandard)) { ride in
                Text(ride.rider)
                    .lineLimit(1)
            }
            .width(min: 80, ideal: 110)

            TableColumn("Type", value: \.environment) { ride in
                RideEnvironmentBadge(environment: ride.environment)
            }
            .width(min: 82, ideal: 92, max: 105)

            TableColumn("Start Location", sortUsing: KeyPathComparator(\Ride.startLocation, comparator: .localizedStandard)) { ride in
                if ride.startLocation.isEmpty {
                    Text("—").foregroundStyle(.tertiary)
                } else {
                    Text(ride.startLocation).lineLimit(1)
                }
            }
            .width(min: 100, ideal: 150)

            TableColumn("Bike", sortUsing: KeyPathComparator(\Ride.bike, comparator: .localizedStandard)) { ride in
                Text(ride.bike)
                    .lineLimit(1)
            }
            .width(min: 95, ideal: 135)

            TableColumn("Distance", value: \.distanceMiles) { ride in
                Text(RideFormatters.formatDistance(ride.distanceMiles))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 78, ideal: 90, max: 115)

            TableColumn("Climbed", value: \.elevationFeet) { ride in
                Text(RideFormatters.formatElevation(ride.elevationFeet))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 76, ideal: 88, max: 115)

            TableColumn("Elapsed", value: \.elapsedMinutes) { ride in
                Text(RideFormatters.formatElapsedHHMM(ride.elapsedMinutes))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 62, ideal: 72, max: 90)

            TableColumn("Avg Speed", value: \.sortableAverageSpeedMph) { ride in
                Text(RideFormatters.formatSpeed(ride.averageSpeedMph))
                    .monospacedDigit()
                    .foregroundStyle(ride.averageSpeedMph == nil ? .tertiary : .primary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 80, ideal: 92, max: 115)

            TableColumn("Strava", sortUsing: KeyPathComparator(\Ride.stravaURL, comparator: .localizedStandard)) { ride in
                if let url = ride.validStravaURL {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Open", systemImage: "arrow.up.right.square")
                            .font(.caption)
                    }
                    .buttonStyle(.link)
                    .help(url.absoluteString)
                } else {
                    Text("—")
                        .foregroundStyle(.tertiary)
                }
            }
            .width(min: 66, ideal: 76, max: 95)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: Ride.ID.self) { selectedIDs in
            let targetRides = rides.filter { selectedIDs.contains($0.id) }
            if targetRides.count == 1, let ride = targetRides.first {
                Button {
                    onEditRide(ride)
                } label: {
                    Label("Edit Ride…", systemImage: "pencil")
                }

                if let url = ride.validStravaURL {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Open in Strava", systemImage: "safari")
                    }
                }

                Divider()

                Button(role: .destructive) {
                    onDeleteRides([ride])
                } label: {
                    Label("Delete Ride…", systemImage: "trash")
                }
            } else if targetRides.count > 1 {
                Button(role: .destructive) {
                    onDeleteRides(targetRides)
                } label: {
                    Label("Delete \(targetRides.count) Rides…", systemImage: "trash")
                }
            }
        } primaryAction: { selectedIDs in
            if selectedIDs.count == 1,
               let id = selectedIDs.first,
               let ride = rides.first(where: { $0.id == id }) {
                onEditRide(ride)
            }
        }
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if totalRideCount == 0 {
            ContentUnavailableView {
                Label("No Rides Recorded", systemImage: "bicycle")
            } description: {
                Text("Add your first bicycle ride or import an existing CSV log to get started.")
            } actions: {
                HStack(spacing: 12) {
                    Button("Add Ride…", action: onAddRide)
                        .buttonStyle(.borderedProminent)
                    Button("Import CSV…", action: onImportCSV)
                        .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isFiltered {
            ContentUnavailableView {
                Label("No Matching Rides", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("None of your \(totalRideCount) recorded rides match the current filters.")
            } actions: {
                Button("Clear Filters", action: onClearFilters)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct RideEnvironmentBadge: View {
    let environment: RideEnvironment

    var body: some View {
        let isOutdoor = environment == .outdoor
        Label(environment.rawValue, systemImage: isOutdoor ? "sun.max.fill" : "house.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(isOutdoor ? Color.green : Color.indigo)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                (isOutdoor ? Color.green : Color.indigo).opacity(0.12),
                in: Capsule()
            )
    }
}
