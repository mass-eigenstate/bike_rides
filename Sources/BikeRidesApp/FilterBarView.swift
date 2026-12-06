import BikeRidesCore
import SwiftUI

/// Horizontal macOS filter bar for filtering rides by Year, Month, Rider, Bike, Type, and search query.
struct FilterBarView: View {
    @Binding var filter: RideFilter
    let availableYears: [Int]
    let availableRiders: [String]
    let availableBikes: [String]

    var body: some View {
        HStack(spacing: 8) {
            Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            // Year Filter
            Picker("Year", selection: $filter.year) {
                Text("All Years").tag(Optional<Int>.none)
                if !availableYears.isEmpty {
                    Divider()
                    ForEach(availableYears, id: \.self) { year in
                        Text(String(year)).tag(Optional(year))
                    }
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 95, maxWidth: 115)
            .help("Filter rides by year")

            // Month Filter
            Picker("Month", selection: $filter.month) {
                Text("All Months").tag(Optional<Int>.none)
                Divider()
                ForEach(1...12, id: \.self) { month in
                    Text(RideFormatters.monthName(for: month)).tag(Optional(month))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 110, maxWidth: 130)
            .help("Filter rides by month")

            // Rider Filter
            Picker("Rider", selection: $filter.rider) {
                Text("All Riders").tag(Optional<String>.none)
                if !availableRiders.isEmpty {
                    Divider()
                    ForEach(availableRiders, id: \.self) { rider in
                        Text(rider).tag(Optional(rider))
                    }
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 110, maxWidth: 150)
            .help("Filter rides by rider")

            // Bike Filter
            Picker("Bike", selection: $filter.bike) {
                Text("All Bikes").tag(Optional<String>.none)
                if !availableBikes.isEmpty {
                    Divider()
                    ForEach(availableBikes, id: \.self) { bike in
                        Text(bike).tag(Optional(bike))
                    }
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 115, maxWidth: 160)
            .help("Filter rides by bike")

            // Ride Type Filter
            Picker("Type", selection: $filter.environment) {
                Text("All Types").tag(Optional<RideEnvironment>.none)
                Divider()
                ForEach(RideEnvironment.allCases) { env in
                    Text(env.rawValue).tag(Optional(env))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 95, maxWidth: 115)
            .help("Filter rides by Outdoor or Indoor")

            // Free-text search
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search rides…", text: $filter.searchText)
                    .textFieldStyle(.plain)
                if !filter.searchText.isEmpty {
                    Button {
                        filter.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Clear search text")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.separator.opacity(0.5), lineWidth: 1)
            )
            .frame(minWidth: 140, maxWidth: 220)
            .help("Search location, rider, bike, date, or Strava URL")

            Spacer()

            if filter.isActive {
                Button {
                    filter.reset()
                } label: {
                    Label("Clear", systemImage: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Reset all active filters")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }
}
