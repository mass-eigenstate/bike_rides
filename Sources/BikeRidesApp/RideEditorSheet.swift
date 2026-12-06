import AppKit
import BikeRidesCore
import SwiftUI

/// Native macOS sheet for adding a new bicycle ride or editing an existing one.
struct RideEditorSheet: View {
    enum Mode {
        case add
        case edit(Ride)

        var title: String {
            switch self {
            case .add: return "Add Bicycle Ride"
            case .edit: return "Edit Bicycle Ride"
            }
        }

        var saveButtonTitle: String {
            switch self {
            case .add: return "Add Ride"
            case .edit: return "Save Changes"
            }
        }
    }

    let mode: Mode
    let knownRiders: [String]
    let knownBikes: [String]
    let knownLocations: [String]
    let onSave: (Ride) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var date: Date
    @State private var rider: String
    @State private var environment: RideEnvironment
    @State private var startLocation: String
    @State private var bike: String
    @State private var distanceText: String
    @State private var elevationText: String
    @State private var elapsedHoursText: String
    @State private var elapsedMinutesText: String
    @State private var stravaURL: String

    private let existingID: UUID?

    init(
        mode: Mode,
        knownRiders: [String],
        knownBikes: [String],
        knownLocations: [String],
        onSave: @escaping (Ride) -> Void
    ) {
        self.mode = mode
        self.knownRiders = knownRiders
        self.knownBikes = knownBikes
        self.knownLocations = knownLocations
        self.onSave = onSave

        switch mode {
        case .add:
            self.existingID = nil
            _date = State(initialValue: RideDate.today.toDate())
            _rider = State(initialValue: knownRiders.count == 1 ? knownRiders[0] : "")
            _environment = State(initialValue: .outdoor)
            _startLocation = State(initialValue: "")
            _bike = State(initialValue: knownBikes.count == 1 ? knownBikes[0] : "")
            _distanceText = State(initialValue: "")
            _elevationText = State(initialValue: "0")
            _elapsedHoursText = State(initialValue: "1")
            _elapsedMinutesText = State(initialValue: "0")
            _stravaURL = State(initialValue: "")
        case .edit(let ride):
            self.existingID = ride.id
            _date = State(initialValue: ride.date.toDate())
            _rider = State(initialValue: ride.rider)
            _environment = State(initialValue: ride.environment)
            _startLocation = State(initialValue: ride.startLocation)
            _bike = State(initialValue: ride.bike)
            _distanceText = State(initialValue: Self.plainNumberString(ride.distanceMiles))
            _elevationText = State(initialValue: Self.plainNumberString(ride.elevationFeet))
            _elapsedHoursText = State(initialValue: String(ride.elapsedMinutes / 60))
            _elapsedMinutesText = State(initialValue: String(ride.elapsedMinutes % 60))
            _stravaURL = State(initialValue: ride.stravaURL)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(mode.title)
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            Form {
                Section("Ride Details") {
                    DatePicker("Date", selection: $date, displayedComponents: .date)

                    HStack {
                        TextField("Rider", text: $rider, prompt: Text("e.g., Alex"))
                        suggestionMenu(items: knownRiders) { rider = $0 }
                    }

                    Picker("Ride Type", selection: $environment) {
                        ForEach(RideEnvironment.allCases) { env in
                            Text(env.rawValue).tag(env)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        TextField(
                            "Starting Location",
                            text: $startLocation,
                            prompt: Text(environment == .indoor ? "e.g., Home Trainer" : "e.g., Golden Gate Park")
                        )
                        suggestionMenu(items: knownLocations) { startLocation = $0 }
                    }

                    HStack {
                        TextField("Bike", text: $bike, prompt: Text("e.g., Specialized Tarmac"))
                        suggestionMenu(items: knownBikes) { bike = $0 }
                    }
                }

                Section("Metrics") {
                    HStack {
                        TextField("Total Distance (miles)", text: $distanceText, prompt: Text("e.g., 24.5"))
                        Text("mi")
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        TextField("Total Climbed (feet)", text: $elevationText, prompt: Text("e.g., 1450"))
                        Text("ft")
                            .foregroundStyle(.secondary)
                    }

                    LabeledContent("Elapsed Time") {
                        HStack(spacing: 12) {
                            HStack(spacing: 4) {
                                TextField("Hours", text: $elapsedHoursText, prompt: Text("0"))
                                    .frame(width: 52)
                                    .multilineTextAlignment(.trailing)
                                    .labelsHidden()
                                Stepper("", value: hoursStepperBinding, in: 0...999)
                                    .labelsHidden()
                                Text("hr")
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 4) {
                                TextField("Minutes", text: $elapsedMinutesText, prompt: Text("0"))
                                    .frame(width: 44)
                                    .multilineTextAlignment(.trailing)
                                    .labelsHidden()
                                Stepper("", value: minutesStepperBinding, in: 0...59)
                                    .labelsHidden()
                                Text("min")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    LabeledContent("Average Speed") {
                        Text(RideFormatters.formatSpeed(previewAverageSpeedMph))
                            .fontWeight(.medium)
                            .monospacedDigit()
                            .foregroundStyle(previewAverageSpeedMph == nil ? .secondary : .primary)
                    }
                }

                Section("Strava") {
                    HStack {
                        TextField(
                            "Strava URL",
                            text: $stravaURL,
                            prompt: Text("https://www.strava.com/activities/...")
                        )
                        if let validURL = Ride.validatedURL(from: stravaURL) {
                            Button {
                                NSWorkspace.shared.open(validURL)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderless)
                            .help("Open Strava link in browser")
                        }
                    }

                    if !Ride.isValidOptionalStravaURL(stravaURL) {
                        Text("Enter a valid http:// or https:// URL, or leave blank.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)

            if let validationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(validationError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }

            Divider()

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(mode.saveButtonTitle) {
                    saveRide()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(validationError != nil)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 500, height: 590)
    }

    private var hoursStepperBinding: Binding<Int> {
        Binding(
            get: { parsedElapsedHours ?? 0 },
            set: { elapsedHoursText = String(min(max($0, 0), 999)) }
        )
    }

    private var minutesStepperBinding: Binding<Int> {
        Binding(
            get: { parsedElapsedMinutes ?? 0 },
            set: { elapsedMinutesText = String(min(max($0, 0), 59)) }
        )
    }

    @ViewBuilder
    private func suggestionMenu(items: [String], onSelect: @escaping (String) -> Void) -> some View {
        if !items.isEmpty {
            Menu {
                ForEach(items, id: \.self) { item in
                    Button(item) { onSelect(item) }
                }
            } label: {
                Image(systemName: "chevron.down.circle")
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Choose from previously entered values")
        }
    }

    private var parsedDistance: Double? {
        let cleaned = distanceText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
        guard let value = Double(cleaned), value.isFinite, value >= 0 else { return nil }
        return value
    }

    private var parsedElevation: Double? {
        let cleaned = elevationText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
        if cleaned.isEmpty { return 0 }
        guard let value = Double(cleaned), value.isFinite, value >= 0 else { return nil }
        return value
    }

    private var parsedElapsedHours: Int? {
        let cleaned = elapsedHoursText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return 0 }
        guard let value = Int(cleaned), (0...999).contains(value) else { return nil }
        return value
    }

    private var parsedElapsedMinutes: Int? {
        let cleaned = elapsedMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return 0 }
        guard let value = Int(cleaned), (0...59).contains(value) else { return nil }
        return value
    }

    private var totalElapsedMinutes: Int? {
        guard let hours = parsedElapsedHours, let minutes = parsedElapsedMinutes else { return nil }
        return hours * 60 + minutes
    }

    private var previewAverageSpeedMph: Double? {
        guard let distance = parsedDistance, let totalMinutes = totalElapsedMinutes, totalMinutes > 0 else { return nil }
        let speed = distance / (Double(totalMinutes) / 60.0)
        return speed.isFinite ? speed : nil
    }

    private var validationError: String? {
        if rider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Please enter the rider's name."
        }
        if bike.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Please enter the bike ridden."
        }
        if parsedDistance == nil {
            return "Distance must be a valid non-negative number."
        }
        if parsedElevation == nil {
            return "Elevation climbed must be a valid non-negative number."
        }
        if parsedElapsedHours == nil {
            return "Elapsed hours must be a whole number between 0 and 999."
        }
        if parsedElapsedMinutes == nil {
            return "Elapsed minutes must be a whole number between 0 and 59."
        }
        if !Ride.isValidOptionalStravaURL(stravaURL) {
            return "Strava URL must start with http:// or https://, or be left blank."
        }
        return nil
    }

    private func saveRide() {
        guard let distance = parsedDistance,
              let elevation = parsedElevation,
              let totalMinutes = totalElapsedMinutes
        else { return }
        let ride = Ride(
            id: existingID ?? UUID(),
            date: RideDate(date: date),
            rider: rider.trimmingCharacters(in: .whitespacesAndNewlines),
            environment: environment,
            startLocation: startLocation.trimmingCharacters(in: .whitespacesAndNewlines),
            bike: bike.trimmingCharacters(in: .whitespacesAndNewlines),
            distanceMiles: distance,
            elevationFeet: elevation,
            elapsedMinutes: totalMinutes,
            stravaURL: stravaURL.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        onSave(ride)
        dismiss()
    }

    private static func plainNumberString(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        if value.rounded() == value, let exactInt = Int64(exactly: value) {
            return String(exactInt)
        }
        return String(format: "%.2f", value)
            .replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }
}
