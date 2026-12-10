// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeskWidgetsKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WidgetCore", targets: ["WidgetCore"]),
        .library(name: "WidgetRuntime", targets: ["WidgetRuntime"]),
        .library(name: "WidgetUI", targets: ["WidgetUI"]),
        .executable(name: "deskwidgets", targets: ["deskwidgets-cli"]),
    ],
    dependencies: [
        // YAML parsing. Only dependency of WidgetCore; justified in the README.
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0"),
    ],
    targets: [
        .target(name: "WidgetCore", dependencies: [.product(name: "Yams", package: "Yams")],
                // A link to Examples/widgets/scripts: the data catalog installs the same scripts as the examples.
                resources: [.copy("Resources/scripts")]),
        .target(name: "WidgetRuntime", dependencies: ["WidgetCore"]),
        .target(name: "WidgetUI", dependencies: ["WidgetCore", "WidgetRuntime"]),
        .executableTarget(name: "deskwidgets-cli", dependencies: ["WidgetCore", "WidgetRuntime", "WidgetUI"]),
        .testTarget(name: "WidgetCoreTests", dependencies: ["WidgetCore"]),
        .testTarget(name: "WidgetRuntimeTests", dependencies: ["WidgetCore", "WidgetRuntime"]),
    ]
)
