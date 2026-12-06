import BikeRidesCore
import SwiftUI

/// Modal preview sheet shown before committing rides imported from a CSV file.
struct CSVImportSheet: View {
    let pending: PendingCSVImport
    let existingRides: [Ride]
    let onConfirm: ([Ride], ImportMode, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var importMode: ImportMode = .append
    @State private var skipDuplicates = true

    private var deduplication: (unique: [Ride], duplicateCount: Int) {
        CSVCodec.partitionDuplicates(incoming: pending.result.rides, existing: existingRides)
    }

    private var ridesToCommit: [Ride] {
        if importMode == .append && skipDuplicates {
            return deduplication.unique
        }
        return pending.result.rides
    }

    private var skippedDuplicateCount: Int {
        if importMode == .append && skipDuplicates {
            return deduplication.duplicateCount
        }
        return 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 4) {
                Text("Import Rides from CSV")
                    .font(.headline)
                Text(pending.fileName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Summary banner
                    HStack(spacing: 12) {
                        Image(systemName: ridesToCommit.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(ridesToCommit.isEmpty ? .orange : .green)

                        VStack(alignment: .leading, spacing: 2) {
                            if importMode == .append && skipDuplicates && deduplication.duplicateCount > 0 && ridesToCommit.isEmpty {
                                Text("All \(pending.result.rides.count) parsed \(pending.result.rides.count == 1 ? "ride already exists" : "rides already exist").")
                                    .font(.body.weight(.medium))
                            } else {
                                Text("Found \(ridesToCommit.count) \(ridesToCommit.count == 1 ? "ride" : "rides") ready to import.")
                                    .font(.body.weight(.medium))
                            }
                            if !pending.result.issues.isEmpty {
                                Text("\(pending.result.issues.count) row warning(s) noted below.")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }

                    // Mode Selection
                    GroupBox("Import Mode") {
                        VStack(alignment: .leading, spacing: 8) {
                            Picker("Import Mode", selection: $importMode) {
                                ForEach(ImportMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.radioGroup)
                            .labelsHidden()

                            if importMode == .append {
                                Toggle("Skip duplicate rides", isOn: $skipDuplicates)
                                    .padding(.top, 2)

                                if deduplication.duplicateCount > 0 {
                                    Text("\(deduplication.duplicateCount) duplicate \(deduplication.duplicateCount == 1 ? "ride" : "rides") detected (matching existing log or repeated in file).")
                                        .font(.caption)
                                        .foregroundStyle(skipDuplicates ? Color.secondary : Color.orange)
                                } else {
                                    Text("No duplicate rides detected.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if importMode == .replace && !existingRides.isEmpty {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.red)
                                    Text("This will permanently remove all \(existingRides.count) currently stored \(existingRides.count == 1 ? "ride" : "rides") before importing.")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                                .padding(.top, 2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                    }

                    // Preview of parsed rides
                    if !ridesToCommit.isEmpty {
                        GroupBox("Preview (first \(min(5, ridesToCommit.count)) of \(ridesToCommit.count))") {
                            VStack(spacing: 6) {
                                HStack {
                                    Text("Date").frame(width: 82, alignment: .leading)
                                    Text("Rider").frame(width: 90, alignment: .leading)
                                    Text("Bike").frame(maxWidth: .infinity, alignment: .leading)
                                    Text("Distance").frame(width: 68, alignment: .trailing)
                                    Text("Elapsed").frame(width: 55, alignment: .trailing)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                                Divider()

                                ForEach(ridesToCommit.prefix(5)) { ride in
                                    HStack {
                                        Text(ride.date.isoString)
                                            .monospacedDigit()
                                            .frame(width: 82, alignment: .leading)
                                        Text(ride.rider)
                                            .lineLimit(1)
                                            .frame(width: 90, alignment: .leading)
                                        Text(ride.bike)
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text(RideFormatters.formatDistance(ride.distanceMiles))
                                            .monospacedDigit()
                                            .frame(width: 68, alignment: .trailing)
                                        Text(RideFormatters.formatElapsedHHMM(ride.elapsedMinutes))
                                            .monospacedDigit()
                                            .frame(width: 55, alignment: .trailing)
                                    }
                                    .font(.caption)
                                }
                            }
                            .padding(4)
                        }
                    }

                    // Issues / Warnings
                    if !pending.result.issues.isEmpty {
                        GroupBox("Row Warnings (\(pending.result.issues.count))") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(pending.result.issues.prefix(15)) { issue in
                                    Text("Line \(issue.lineNumber): \(issue.reason)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if pending.result.issues.count > 15 {
                                    Text("…and \(pending.result.issues.count - 15) more warning(s).")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(4)
                        }
                    }
                }
                .padding(20)
            }

            Divider()

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(importMode == .replace ? "Replace & Import" : "Import Rides") {
                    onConfirm(ridesToCommit, importMode, skippedDuplicateCount)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(importMode == .replace ? .red : .accentColor)
                .keyboardShortcut(.defaultAction)
                .disabled(ridesToCommit.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 560, height: 510)
    }
}
