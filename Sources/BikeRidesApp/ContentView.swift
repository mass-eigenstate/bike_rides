import AppKit
import BikeRidesCore
import SwiftUI
import UniformTypeIdentifiers

/// Main BikeRides window view combining Summary Bar, Filter Bar, Ride Table, Toolbar, and Dialogs.
struct ContentView: View {
    @Bindable var viewModel: RideStoreViewModel

    var body: some View {
        VStack(spacing: 0) {
            SummaryBarView(
                summary: viewModel.summary,
                totalRideCount: viewModel.allRides.count,
                isFiltered: viewModel.filter.isActive
            )

            Divider()

            FilterBarView(
                filter: $viewModel.filter,
                availableYears: viewModel.availableYears,
                availableRiders: viewModel.availableRiders,
                availableBikes: viewModel.availableBikes
            )

            if let statusMessage = viewModel.statusBannerMessage {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.blue)
                    Text(statusMessage)
                        .font(.caption)
                    Spacer()
                    Button {
                        viewModel.statusBannerMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.blue.opacity(0.08))
            }

            Divider()

            RideTableView(
                rides: viewModel.filteredAndSortedRides,
                totalRideCount: viewModel.allRides.count,
                isFiltered: viewModel.filter.isActive,
                selection: $viewModel.selectedRideIDs,
                sortOrder: $viewModel.sortOrder,
                onAddRide: { viewModel.isPresentingAddSheet = true },
                onEditRide: { ride in viewModel.editingRide = ride },
                onDeleteRides: { rides in viewModel.requestDelete(rides) },
                onImportCSV: presentCSVOpenPanel,
                onClearFilters: { viewModel.clearFilters() }
            )

            if viewModel.selectedRides.count > 1 {
                let selected = viewModel.selectedRides
                let selectionSummary = RideSummary(rides: selected)
                Divider()
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text("\(selected.count) rides selected")
                        .font(.subheadline.weight(.medium))
                    Text("•  \(RideFormatters.formatDistance(selectionSummary.totalDistanceMiles))  •  \(RideFormatters.formatDurationHoursMinutes(selectionSummary.totalElapsedMinutes))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    Button("Clear Selection") {
                        viewModel.selectedRideIDs.removeAll()
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)

                    Button(role: .destructive) {
                        viewModel.requestDeleteSelectedRides()
                    } label: {
                        Label("Delete \(selected.count) Rides…", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.bar)
            }
        }
        .frame(minWidth: 960, minHeight: 540)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    viewModel.isPresentingAddSheet = true
                } label: {
                    Label("Add Ride", systemImage: "plus")
                }
                .help("Add a new bicycle ride (⌘N)")

                Button {
                    viewModel.beginEditingSelectedRide()
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .disabled(viewModel.selectedRide == nil)
                .help("Edit selected ride (⌘E)")

                Button {
                    viewModel.requestDeleteSelectedRides()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(viewModel.selectedRides.isEmpty)
                .help(
                    viewModel.selectedRides.count > 1
                        ? "Delete \(viewModel.selectedRides.count) selected rides (⌘⌫)"
                        : "Delete selected ride (⌘⌫)"
                )
            }

            ToolbarItemGroup(placement: .automatic) {
                Button {
                    presentCSVOpenPanel()
                } label: {
                    Label("Import CSV", systemImage: "square.and.arrow.down")
                }
                .help("Import rides from a CSV file (⇧⌘I)")

                Menu {
                    Button("Export Filtered Rides as CSV…") {
                        presentCSVSavePanel(filteredOnly: true)
                    }
                    .disabled(viewModel.filteredAndSortedRides.isEmpty)

                    Button("Export All Rides as CSV…") {
                        presentCSVSavePanel(filteredOnly: false)
                    }
                    .disabled(viewModel.allRides.isEmpty)
                } label: {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                } primaryAction: {
                    presentCSVSavePanel(filteredOnly: true)
                }
                .disabled(viewModel.allRides.isEmpty)
                .help("Export filtered rides (click) or choose filtered vs. all rides (menu)")
            }
        }
        .sheet(isPresented: $viewModel.isPresentingAddSheet) {
            RideEditorSheet(
                mode: .add,
                knownRiders: viewModel.availableRiders,
                knownBikes: viewModel.availableBikes,
                knownLocations: viewModel.knownLocations,
                onSave: { newRide in
                    viewModel.addRide(newRide)
                }
            )
        }
        .sheet(item: $viewModel.editingRide) { ride in
            RideEditorSheet(
                mode: .edit(ride),
                knownRiders: viewModel.availableRiders,
                knownBikes: viewModel.availableBikes,
                knownLocations: viewModel.knownLocations,
                onSave: { updatedRide in
                    viewModel.updateRide(updatedRide)
                }
            )
        }
        .sheet(item: $viewModel.pendingCSVImport) { pending in
            CSVImportSheet(
                pending: pending,
                existingRides: viewModel.allRides,
                onConfirm: { rides, mode, skipped in
                    viewModel.commitCSVImport(rides: rides, mode: mode, skippedDuplicates: skipped)
                }
            )
        }
        .alert(
            viewModel.ridesPendingDeletion.count == 1
                ? "Delete Ride?"
                : "Delete \(viewModel.ridesPendingDeletion.count) Rides?",
            isPresented: Binding(
                get: { !viewModel.ridesPendingDeletion.isEmpty },
                set: { if !$0 { viewModel.ridesPendingDeletion = [] } }
            ),
            presenting: viewModel.ridesPendingDeletion
        ) { rides in
            Button(
                rides.count == 1 ? "Delete" : "Delete \(rides.count) Rides",
                role: .destructive
            ) {
                viewModel.confirmDelete(rides)
            }
            Button("Cancel", role: .cancel) {
                viewModel.ridesPendingDeletion = []
            }
        } message: { rides in
            if rides.count == 1, let ride = rides.first {
                Text("Delete \(ride.rider)'s \(RideFormatters.formatDistance(ride.distanceMiles)) ride on \(ride.date.isoString)? This cannot be undone.")
            } else {
                let totalDistance = RideSummary(rides: rides).totalDistanceMiles
                Text("Delete \(rides.count) selected rides totaling \(RideFormatters.formatDistance(totalDistance))? This cannot be undone.")
            }
        }
        .alert(
            "Error",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                viewModel.errorMessage = nil
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .bikeRidesImportCSV)) { _ in
            presentCSVOpenPanel()
        }
        .onReceive(NotificationCenter.default.publisher(for: .bikeRidesExportFilteredCSV)) { _ in
            presentCSVSavePanel(filteredOnly: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .bikeRidesExportAllCSV)) { _ in
            presentCSVSavePanel(filteredOnly: false)
        }
    }

    // MARK: - Native macOS File Panels

    private func presentCSVOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Rides from CSV"
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        if panel.runModal() == .OK, let url = panel.url {
            viewModel.prepareCSVImport(from: url)
        }
    }

    private func presentCSVSavePanel(filteredOnly: Bool) {
        let count = filteredOnly ? viewModel.filteredAndSortedRides.count : viewModel.allRides.count
        guard count > 0 else {
            if filteredOnly && !viewModel.allRides.isEmpty {
                viewModel.statusBannerMessage = "No matching rides to export. Clear filters or choose \"Export All Rides as CSV…\" from the Export menu."
            }
            return
        }

        let panel = NSSavePanel()
        panel.title = filteredOnly && viewModel.filter.isActive
            ? "Export Filtered Rides as CSV"
            : "Export Rides as CSV"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        let suffix = filteredOnly && viewModel.filter.isActive ? "-filtered" : ""
        panel.nameFieldStringValue = "bike-rides-\(RideDate.today.isoString)\(suffix).csv"

        if panel.runModal() == .OK, let url = panel.url {
            viewModel.exportCSV(filteredOnly: filteredOnly, to: url)
        }
    }
}

extension Notification.Name {
    static let bikeRidesImportCSV = Notification.Name("BikeRides.ImportCSV")
    static let bikeRidesExportFilteredCSV = Notification.Name("BikeRides.ExportFilteredCSV")
    static let bikeRidesExportAllCSV = Notification.Name("BikeRides.ExportAllCSV")
}
