// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BikeRides",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "BikeRidesCore",
            targets: ["BikeRidesCore"]
        ),
        .executable(
            name: "BikeRidesApp",
            targets: ["BikeRidesApp"]
        ),
    ],
    targets: [
        .target(
            name: "BikeRidesCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "BikeRidesApp",
            dependencies: ["BikeRidesCore"]
        ),
        .testTarget(
            name: "BikeRidesCoreTests",
            dependencies: ["BikeRidesCore"]
        ),
    ]
)
