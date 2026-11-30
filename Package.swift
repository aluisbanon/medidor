// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Medidor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CSensors",
            path: "Sources/CSensors",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        .executableTarget(
            name: "Medidor",
            dependencies: ["CSensors"],
            path: "Sources/Medidor",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("ServiceManagement")]
        )
    ]
)
