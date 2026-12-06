import AppKit
import BikeRidesCore
import SwiftUI

final class BikeRidesAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct BikeRidesApp: App {
    @NSApplicationDelegateAdaptor(BikeRidesAppDelegate.self) private var appDelegate
    @State private var viewModel: RideStoreViewModel

    init() {
        let repository: any RideRepository
        do {
            let dbURL = try SQLiteRideRepository.defaultDatabaseURL()
            repository = try SQLiteRideRepository(url: dbURL)
        } catch {
            // Fallback to in-memory database if Application Support is somehow inaccessible
            let fallback = try! SQLiteRideRepository(path: ":memory:")
            repository = fallback
            let vm = RideStoreViewModel(repository: fallback)
            vm.errorMessage = "Opened temporary in-memory database because disk storage failed: \(error.localizedDescription)"
            _viewModel = State(initialValue: vm)
            return
        }
        _viewModel = State(initialValue: RideStoreViewModel(repository: repository))
    }

    var body: some Scene {
        Window("BikeRides", id: "main") {
            ContentView(viewModel: viewModel)
        }
        .defaultSize(width: 1180, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Ride…") {
                    viewModel.isPresentingAddSheet = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                Button("Import CSV…") {
                    NotificationCenter.default.post(name: .bikeRidesImportCSV, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Button("Export Filtered Rides as CSV…") {
                    NotificationCenter.default.post(name: .bikeRidesExportFilteredCSV, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.filteredAndSortedRides.isEmpty)

                Button("Export All Rides as CSV…") {
                    NotificationCenter.default.post(name: .bikeRidesExportAllCSV, object: nil)
                }
                .disabled(viewModel.allRides.isEmpty)
            }

            CommandMenu("Ride") {
                Button("Edit Selected Ride…") {
                    viewModel.beginEditingSelectedRide()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.selectedRide == nil)

                Button(
                    viewModel.selectedRides.count > 1
                        ? "Delete \(viewModel.selectedRides.count) Selected Rides…"
                        : "Delete Selected Ride…"
                ) {
                    viewModel.requestDeleteSelectedRides()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(viewModel.selectedRides.isEmpty)

                Divider()

                Button("Open Strava Link") {
                    if let url = viewModel.selectedRide?.validStravaURL {
                        NSWorkspace.shared.open(url)
                    }
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(viewModel.selectedRide?.validStravaURL == nil)

                Divider()

                Button("Clear Filters") {
                    viewModel.clearFilters()
                }
                .keyboardShortcut("f", modifiers: [.command, .option])
                .disabled(!viewModel.filter.isActive)
            }
        }
    }
}
