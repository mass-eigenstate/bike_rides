import BikeRidesCore
import SwiftUI

/// Displays live aggregate statistics for the currently filtered rides.
struct SummaryBarView: View {
    let summary: RideSummary
    let totalRideCount: Int
    let isFiltered: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                SummaryStatCard(
                    title: "Rides",
                    value: summary.rideCount.formatted(.number.grouping(.automatic)),
                    subtitle: isFiltered ? "of \(totalRideCount) total" : "recorded",
                    systemImage: "bicycle",
                    tint: .blue
                )

                SummaryStatCard(
                    title: "Total Distance",
                    value: RideFormatters.formatDistance(summary.totalDistanceMiles),
                    subtitle: avgSpeedSubtitle,
                    systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                    tint: .green
                )

                SummaryStatCard(
                    title: "Total Climbed",
                    value: RideFormatters.formatElevation(summary.totalElevationFeet),
                    subtitle: "elevation gain",
                    systemImage: "mountain.2",
                    tint: .orange
                )

                SummaryStatCard(
                    title: "Total Time",
                    value: RideFormatters.formatDurationHoursMinutes(summary.totalElapsedMinutes),
                    subtitle: "hours & minutes",
                    systemImage: "clock",
                    tint: .purple
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var avgSpeedSubtitle: String {
        if let overallSpeed = summary.overallAverageSpeedMph {
            return "avg \(RideFormatters.formatSpeed(overallSpeed))"
        }
        return "miles ridden"
    }
}

private struct SummaryStatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.separator.opacity(0.4), lineWidth: 1)
        )
    }
}
