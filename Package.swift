// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeskWidgetsKit",
    // The language the keys of every Localizable.xcstrings are written in.
    defaultLocalization: "en",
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
                // A link to Examples/widgets: the editor's templates and data catalog are the examples themselves.
                resources: [.copy("Resources/widgets"), .process("Resources/Localizable.xcstrings")]),
        .target(name: "WidgetRuntime", dependencies: ["WidgetCore"]),
        .target(name: "WidgetUI", dependencies: ["WidgetCore", "WidgetRuntime"],
                resources: [.process("Resources")]),
        .executableTarget(name: "deskwidgets-cli", dependencies: ["WidgetCore", "WidgetRuntime", "WidgetUI"]),
        .testTarget(name: "WidgetCoreTests", dependencies: ["WidgetCore"]),
        .testTarget(name: "WidgetRuntimeTests", dependencies: ["WidgetCore", "WidgetRuntime"]),
        .testTarget(name: "WidgetUITests", dependencies: ["WidgetUI"]),
    ]
)
